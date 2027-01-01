-- Copyright © 2026 Squallqt. All rights reserved.

---Look of the worn tyres and tracks: lugs shortened, rounded or cut flat, rubber cracked by its age, sidewall folded without air
RMS_TyreLook = {}

local MATERIAL_FILE = "objects/tyres/wornTyre.i3d"
local GAME_SHADER, MUD_SHADER = "data/shaders/vehicleShader.xml", "data/shaders/tireMudShader.xml"
local TYRE_VARIATION, TYRE_VARIATION_UV2 = "tirePressureDeformation", "tirePressureDeformation_vmaskUV2"
local CROWN = 0.004 -- m, height of the middle of the tread over the radius of the wheel
local MIN_DRAWN_HEIGHT = 10 -- mm
local USUAL_SHAPE = { drop = 0.08, width = 0.45, floor = 0.257 }
local USUAL_TRACKS = { [true] = { top = 87, height = 50 }, [false] = { top = 107, height = 42 } } -- mm, rubber or steel
local MUD_FREE_SHARE = 0.5
local MUD_SQUASH = 0.22 -- share of its sidewall a tyre squashes by before the mud no longer lies on it
local RIM_SHARE, RIM_LIMITS = 0.5, { 0.3, 0.75 } -- share of the radius of the tyre
local NO_FLANK = { 0, 0, 0, 0 }
local STEEL_FOOT = -1
local LOST_STEP, ROAD_STEP, SQUASH_STEP = 0.0004, 0.03, 0.001 -- m, share, m
local USUAL_SQUASH = { -0.57, -0.98 } -- share of the radius a tyre squashes from and to
local HANGING_SQUASH = 0.01 -- m, less does not show under a wheel that hangs
local SLOPE_STEP, SLOPE_TIME = 0.005, 100 -- share, ms a tyre takes to lie on the next slope
-- a machine may stand on a low loader
local STANDING_MASK = RMS_Utils.GROUND_MASK + CollisionFlag.VEHICLE
local PARAMETER_NAMES = { "scratches_dirt_snow_wetness", "dirtColor", "colorScale", "smoothnessScale", "metalnessScale", "clearCoatIntensity",
    "clearCoatSmoothness", "porosity", "alphaBlendingClipThreshold", "ssrParameters", "morphPos", "prevMorphPos", "scrollPos", "prevScrollPos",
    "lengthAndRadius" }
local MAP_NAMES = { "detailSpecular", "detailNormal", "detailDiffuse", "dirtSpecular", "dirtNormal", "dirtDiffuse", "waterDroplets", "trackArray" }

local wornMaterials

---Returns the materials of the worn tyres by shader variation
-- @return table materials materials
local function getWornMaterials()
    if wornMaterials == nil then
        wornMaterials = {}
        local root = loadI3DFile(RealisticMechanicalSystems.modDirectory .. MATERIAL_FILE, false, false, false)
        link(getRootNode(), root)
        setVisibility(root, false)
        local holders = getChildAt(root, 0)
        for index = 0, getNumOfChildren(holders) - 1 do
            local holder = getChildAt(holders, index)
            wornMaterials[getName(holder)] = getMaterial(holder, 0)
        end
    end
    return wornMaterials
end

---Returns the radius of the rim of a tyre: the diameter of its outer rim given by the game, else the one read in the name of its file
-- @param table visualWheel visual wheel of the tyre
-- @return float rim radius of the rim (m)
local function getRimRadius(visualWheel)
    local inches = visualWheel.rimDiameter
    if inches == nil then
        local size = string.match(visualWheel.externalXMLFilename or "", "([^/]+)%.xml$") or ""
        local whole, tenth = string.match(size, "[Rr](%d+)_?(%d?)")
        if whole == nil then
            whole, tenth = string.match(size, "__(%d+)_?(%d?)$")
        end
        inches = whole ~= nil and tonumber(whole) + (tenth ~= "" and tonumber(tenth) / 10 or 0) or nil
    end
    local radius = visualWheel.radius
    local rim = inches ~= nil and inches * 0.0254 / 2 or nil
    if rim == nil or rim < RIM_LIMITS[1] * radius or rim > RIM_LIMITS[2] * radius then
        return RIM_SHARE * radius
    end
    return rim
end

---Returns the shape of the tread of a tyre
-- @param table? model tread of the model in RMS_TyreTreadData
-- @param string? size size of the tyre
-- @param float? height tread height new (mm)
-- @param table visualWheel visual wheel of the tyre
-- @return table? shape top, height, drop and drop of the grooves at the edge, half width of the tread, ends of the lugs on the sidewall and
-- foot of those painted on it, radius of the rim (m)
function RMS_TyreLook.getTyreShape(model, size, height, visualWheel)
    local sizes = model ~= nil and model.sizes[size] or nil
    local drawnHeight = sizes ~= nil and sizes[2] or height
    if drawnHeight == nil then
        return nil
    end
    local usual = model or USUAL_SHAPE
    local halfWidth = usual.width * visualWheel.width
    local shape = { top = visualWheel.radius + CROWN, height = math.max(drawnHeight, MIN_DRAWN_HEIGHT) / 1000, drop = usual.drop * halfWidth,
        floor = usual.floor * halfWidth, halfWidth = halfWidth, flank = NO_FLANK, foot = 0, rim = getRimRadius(visualWheel) }
    if sizes ~= nil then
        -- the ends of the lugs run down the sidewall, from the worn edge of the tread
        local edge = shape.top - shape.height - (shape.drop + shape.floor) / 2
        if sizes[3] ~= nil then
            shape.flank = { usual.flank[1] * visualWheel.width / 2, usual.flank[2] * visualWheel.width / 2, edge, edge - sizes[3] / 1000 }
        end
        shape.foot = shape.top - sizes[4] / 1000
    end
    return shape
end

---Returns the shape of the lugs of a track
-- @param table crawler crawler of the game
-- @param boolean isRubber true for a rubber belt, false for steel links
-- @return table? shape top, height, drop and half width of the lugs (m), the usual ones for a belt RMS does not know, nil for rigid links
function RMS_TyreLook.getTrackShape(crawler, isRubber)
    local track = RMS_TyreTreadData.tracks[string.match(crawler.filename or "", "([^/]+)%.i3d$") or ""]
    if track == nil then
        if #crawler.scrollerNodes == 0 then
            return nil
        end
        track = USUAL_TRACKS[isRubber]
    end
    return { top = track.top / 1000, height = track.height / 1000, drop = 0, floor = 0, halfWidth = 1, flank = NO_FLANK,
        foot = track.isRigid and STEEL_FOOT or 0 }
end

---Returns the shapes of a node and of those under it
-- @param entityId node node
-- @return table shapes nodes
local function getShapes(node)
    local shapes = getHasClassId(node, ClassIds.SHAPE) and { node } or {}
    I3DUtil.iterateRecursively(node, function(subNode)
        if getHasClassId(subNode, ClassIds.SHAPE) then
            table.insert(shapes, subNode)
        end
    end)
    return shapes
end

---Tells whether the wear of a tyre can be shown
-- @param table visualPart tyre of the game
-- @return boolean isWearable false for a steel wheel, welded of several materials, and for a tyre with the shader of a mod
function RMS_TyreLook.getIsWearable(visualPart)
    local isWearable = false
    for _, node in ipairs(getShapes(visualPart.node)) do
        local filename = getMaterialCustomShaderFilename(getMaterial(node, 0)) or ""
        local isMud = string.endsWith(filename, MUD_SHADER)
        if getNumOfMaterials(node) > 1 or not isMud and filename ~= "" and not string.endsWith(filename, GAME_SHADER) then
            return false
        end
        isWearable = isWearable or not isMud
    end
    return isWearable
end

---Returns the worn material of a part of a node
-- @param entityId node node of a tyre or track
-- @param integer index index of its material
-- @param boolean isPlain true for a tyre or rigid links the game does not squash
-- @return entityId? material worn material, nil for a material of another shader
local function getWornMaterial(node, index, isPlain)
    local material = getMaterial(node, index)
    local filename, variation = getMaterialCustomShaderFilename(material) or "", getMaterialCustomShaderVariation(material) or ""
    if not string.endsWith(filename, GAME_SHADER) and not (isPlain and filename == "") then
        return nil
    end
    if isPlain then
        variation = string.find(variation, "vmaskUV2", 1, true) ~= nil and TYRE_VARIATION_UV2 or TYRE_VARIATION
    end
    return getWornMaterials()[variation]
end

---Returns the nodes that draw a tyre or track and the mud on it
-- @param table part tyre or track
-- @return table nodes nodes of the rubber or of the steel, with the shape of their tread
-- @return table mudNodes nodes of the mud, with the shape of their tread
local function findNodes(part)
    local nodes, mudNodes, isAdded = {}, {}, {}
    local function add(node, shape, isPlain, tyre)
        local isWorn = false
        for index = 0, getNumOfMaterials(node) - 1 do
            isWorn = isWorn or getWornMaterial(node, index, isPlain) ~= nil
        end
        if isWorn then
            table.insert(nodes, { node = node, shape = shape, isPlain = isPlain, tyre = tyre })
            isAdded[node] = true
        elseif not isPlain and getHasShaderParameter(node, "mudAmount") then
            table.insert(mudNodes, { node = node, shape = shape, tyre = tyre })
        end
    end
    for _, tyre in ipairs(part.tyres) do
        for _, node in ipairs(tyre.shape ~= nil and tyre.visualPart.tireNodes or {}) do
            add(node, tyre.shape, false, tyre)
        end
        for _, node in ipairs(tyre.shape ~= nil and getShapes(tyre.visualPart.node) or {}) do
            if not isAdded[node] then
                add(node, tyre.shape, true, tyre)
            end
        end
    end
    for _, entry in ipairs(part.crawlers or {}) do
        for _, scroller in ipairs(entry.crawler.scrollerNodes) do
            for _, node in pairs(scroller.nodes) do
                add(node, entry.shape, false)
            end
        end
        if #entry.crawler.scrollerNodes == 0 and entry.shape ~= nil then
            for _, node in ipairs(getShapes(entry.crawler.loadedCrawler)) do
                add(node, entry.shape, true)
            end
        end
    end
    return nodes, mudNodes
end

---Gives a part of a node the worn material with its own textures and shader parameters
-- @param entityId node node of a tyre or track
-- @param integer index index of its material
-- @param boolean isPlain true for a tyre or rigid links the game does not squash
-- @param float? radius radius of the tyre (m), nil for the links of a track
local function setWornMaterial(node, index, isPlain, radius)
    local original, material = getMaterial(node, index), getWornMaterial(node, index, isPlain)
    if material == nil then
        return
    end
    material = setMaterialDiffuseMapFromFile(material, getMaterialDiffuseMapFilename(original), true, true, false)
    material = setMaterialNormalMapFromFile(material, getMaterialNormalMapFilename(original), true, false, true)
    material = setMaterialGlossMapFromFile(material, getMaterialGlossMapFilename(original), true, false, true)
    for _, name in ipairs(MAP_NAMES) do
        local filename = getMaterialCustomMapFilename(original, name)
        if not string.isNilOrWhitespace(filename) then
            material = setMaterialCustomMapFromFile(material, name, filename, true, getMaterialCustomMapIsSRGB(original, name), true)
        end
    end
    local values = {}
    for _, name in ipairs(PARAMETER_NAMES) do
        if getHasShaderParameter(node, name) then
            values[name] = { getShaderParameter(node, name, index) }
        end
    end
    setMaterial(node, material, index)
    for name, value in pairs(values) do
        setShaderParameter(node, name, value[1], value[2], value[3], value[4], false, index)
    end
    if isPlain then
        local from = radius ~= nil and USUAL_SQUASH[1] * radius or nil
        local to = radius ~= nil and USUAL_SQUASH[2] * radius or nil
        setShaderParameter(node, "morphPos", from, to, nil, 0, false, index)
        setShaderParameter(node, "prevMorphPos", from, to, nil, 0, false, index)
    end
end

---Gives a tyre or track the worn material
-- @param table part tyre or track
-- @return table look nodes drawn with it and nodes of the mud
local function newLook(part)
    local look = { drop = 0, space = 0, slopeX = 0, slopeZ = 0 }
    look.nodes, look.mudNodes = findNodes(part)
    for _, entry in ipairs(look.nodes) do
        for index = 0, getNumOfMaterials(entry.node) - 1 do
            setWornMaterial(entry.node, index, entry.isPlain, entry.tyre ~= nil and entry.tyre.visualWheel.radius or nil)
        end
    end
    part.look = look
    return look
end

---Shows the wear of a tyre or track, its material staying the one of the game until it first wears
-- @param table part tyre or track
-- @param float treadLost share of the tread gone
-- @param float cracks share of the cracks its age gives the rubber
function RMS_TyreLook.apply(part, treadLost, cracks)
    local shape = part.shape
    if shape == nil or g_dedicatedServer ~= nil then
        return
    end
    local lost = treadLost * shape.height
    local look = part.look
    if look == nil then
        if lost < LOST_STEP and cracks == 0 then
            return
        end
        look = newLook(part)
    elseif look.lost ~= nil and math.abs(lost - look.lost) < LOST_STEP and (lost > 0 or look.lost == 0) and math.abs(part.roadShare - look.roadShare) < ROAD_STEP
        and cracks == look.cracks then
        return
    end

    for _, entry in ipairs(look.nodes) do
        local tread = entry.shape
        setShaderParameter(entry.node, "wearShape", treadLost * tread.height, tread.height, tread.top, tread.drop, false)
        setShaderParameter(entry.node, "wearLook", part.roadShare, cracks, tread.halfWidth, tread.floor, false)
        setShaderParameter(entry.node, "wearFlank", tread.flank[1], tread.flank[2], tread.flank[3], tread.flank[4], false)
        setShaderParameter(entry.node, "wearFoot", tread.foot, 0, 0, 0, false)
        setShaderParameter(entry.node, "wearRim", tread.rim or 0, 0, 0, 0, false)
    end
    -- the mud of a tyre sinks with its lugs, low lugs of a track hold none
    for _, entry in ipairs(look.mudNodes) do
        if part.isTrack then
            setVisibility(entry.node, treadLost < MUD_FREE_SHARE)
        else
            local scale = 1 - treadLost * entry.shape.height / entry.shape.top
            setScale(entry.node, 1, scale, scale)
        end
    end
    look.lost, look.roadShare, look.cracks = lost, part.roadShare, cracks
end

local standing = {}

---
function standing:onRaycastHit(object, x, y, z, distance, normalX, normalY, normalZ)
    local carrier = g_currentMission:getNodeObject(object)
    if distance < self.distance and (carrier == nil or carrier.rootVehicle ~= self.rootVehicle) then
        self.distance, self.normalX, self.normalY, self.normalZ = distance, normalX, math.max(normalY, 0.5), normalZ
    end
    return true
end

---Returns the height left under a squashed tyre whose wheel hangs, down to what is not of its own vehicle, and reads the slope it lies on
-- @param table part tyre
-- @param float share share of the way to that slope the tyre takes
-- @return float space height (m), its whole squash without ground in reach
local function getSpace(part, share)
    local physics, visualPart, look = part.wheels[1].wheel.physics, part.tyres[1].visualPart, part.look
    local x, y, z = getWorldTranslation(visualPart.node)
    standing.rootVehicle, standing.distance = physics.vehicle.rootVehicle, math.huge
    standing.normalX, standing.normalY, standing.normalZ = 0, 1, 0
    raycastAll(x, y, z, 0, -1, 0, physics.radiusOriginal, "onRaycastHit", standing, STANDING_MASK)
    standing.rootVehicle = nil
    -- the game leaves no ground under a wheel for the frame it draws its track in
    if standing.distance == math.huge and physics.contact ~= WheelContactType.NONE then
        return look.space
    end
    look.slopeX = look.slopeX + (standing.normalX / standing.normalY - look.slopeX) * share
    look.slopeZ = look.slopeZ + (standing.normalZ / standing.normalY - look.slopeZ) * share
    return math.clamp(standing.distance * standing.normalY - physics.radius + part.drop + visualPart.deformation, 0, look.drop)
end

---Returns the squash a tyre shows for the air its wheel lacks
-- @param table part tyre
-- @param table tyre tyre of the part
-- @return float squash squash (m), less for a smaller twin tyre on the same hub
local function getShownSquash(part, tyre)
    local look, radius = part.look, part.wheels[1].wheel.physics.radiusOriginal
    local gap = math.max(radius + RMS_TyreWear.getTreadLost(part) * tyre.shape.height - tyre.visualWheel.radius, 0)
    return math.max(look.drop - look.space - gap, 0)
end

---Squashes the mud of a wheel as much as its tyres, none left on a tyre that folds
-- @param table part tyre
local function drawMud(part)
    for _, entry in ipairs(part.look.mudNodes) do
        local tyre = entry.tyre
        local shown = getShownSquash(part, tyre)
        local squash = math.max(tyre.visualPart.deformation - part.rise, 0) + shown
        setShaderParameter(entry.node, "morphPos", nil, nil, nil, squash, false)
        setShaderParameter(entry.node, "prevMorphPos", nil, nil, nil, squash, false)
        setVisibility(entry.node, shown < MUD_SQUASH * (tyre.visualWheel.radius - tyre.shape.rim))
    end
end

---Draws a tyre squashed by the air it lacks, down to the ground alone
-- @param table part tyre
-- @param float space height left under it (m)
local function drawSquash(part, space)
    local look = part.look
    look.space, look.shownX, look.shownZ = space, look.slopeX, look.slopeZ
    for _, entry in ipairs(look.nodes) do
        setShaderParameter(entry.node, "tyreAir", getShownSquash(part, entry.tyre), entry.shape.rim + RMS_Config.TYRES.SQUASH.flange, 0, 0, false)
        setShaderParameter(entry.node, "tyreSlope", look.slopeX, look.slopeZ, 0, 0, false)
    end
    drawMud(part)
end

---Squashes a tyre by the air it lacks, folding its sidewall as its rim comes down
-- @param table part tyre
-- @param float drop height its hub lost by the air it lacks (m)
function RMS_TyreLook.squash(part, drop)
    if part.shape == nil or g_dedicatedServer ~= nil then
        return
    end
    local look = part.look
    if look == nil then
        if drop < SQUASH_STEP then
            return
        end
        look = newLook(part)
        RMS_TyreLook.apply(part, 0, 0)
    elseif math.abs(drop - look.drop) < SQUASH_STEP and (drop > 0 or look.drop == 0) then
        return
    end

    look.drop = drop
    for _, tyre in ipairs(part.tyres) do
        tyre.visualPart.rmsMuddyPart = drop > 0 and part or nil
    end
    local isFollowed = drop >= HANGING_SQUASH
    part.tyres[1].visualPart.rmsSquashedPart = isFollowed and part or nil
    drawSquash(part, isFollowed and getSpace(part, 1) or 0)
end

---Draws the tyres of a wheel with the squash the game gives them, less the height their air raises it by
-- @param table part tyre
function RMS_TyreLook.drawLoad(part)
    for _, tyre in ipairs(g_dedicatedServer == nil and part.tyres or {}) do
        local squash = math.max(tyre.visualPart.deformation - part.rise, 0)
        for _, node in ipairs(tyre.visualPart.tireNodes) do
            setShaderParameter(node, "morphPos", nil, nil, nil, squash, false)
            setShaderParameter(node, "prevMorphPos", nil, nil, nil, squash, false)
        end
    end
end

---Raises a wheel by the air it has too much of, its tyres less squashed by their load
-- @param table part tyre
-- @param float rise height its hub gained (m), 0 to give its tyres back to the game
function RMS_TyreLook.raise(part, rise)
    if rise == part.rise or g_dedicatedServer ~= nil then
        return
    end
    part.rise = rise
    for _, tyre in ipairs(part.tyres) do
        tyre.visualPart.rmsRaisedPart = rise > 0 and part or nil
    end
    RMS_TyreLook.drawLoad(part)
end

---Returns how much lower than its physics a wheel is drawn, for its tyre to lie on the ground
-- @param table part tyre
-- @param table visualPart visual part of one of its tyres
-- @return float height height (m)
function RMS_TyreLook.getHubLoss(part, visualPart)
    return math.max(visualPart.deformation, part.rise)
end

---
WheelVisualPartTire.update = Utils.overwrittenFunction(WheelVisualPartTire.update, function(self, superFunc, ...)
    local deformation, isDrawnLate = self.deformation, self.derformationPrevDirty
    local changed, suspensionLength = superFunc(self, ...)
    local isDrawn, isMudDrawn = self.deformation ~= deformation or isDrawnLate, false
    local part = self.rmsSquashedPart
    if part ~= nil then
        local look, space = part.look, getSpace(part, math.min(g_currentDt / SLOPE_TIME, 1))
        if math.abs(space - look.space) >= SQUASH_STEP or math.abs(look.slopeX - look.shownX) + math.abs(look.slopeZ - look.shownZ) >= SLOPE_STEP then
            drawSquash(part, space)
            changed, isMudDrawn = true, true
        end
    end
    local muddyPart, raisedPart = self.rmsMuddyPart, self.rmsRaisedPart
    if muddyPart ~= nil and isDrawn and not isMudDrawn then
        drawMud(muddyPart)
    end
    if raisedPart ~= nil then
        if isDrawn then
            RMS_TyreLook.drawLoad(raisedPart)
        end
        suspensionLength = suspensionLength + RMS_TyreLook.getHubLoss(raisedPart, self) - self.deformation
    end
    return changed, suspensionLength
end)

---Returns how much lower than its physics the game draws a wheel, its tyres squashed by their load
-- @param table wheel wheel
-- @return float height height (m)
local function getDrawnLoss(wheel)
    -- the game loads the chocks of a wheel before its tyres
    local height, visualWheels = 0, wheel.visualWheels or {}
    local visualWheel = visualWheels[#visualWheels]
    for _, visualPart in ipairs(visualWheel ~= nil and visualWheel.visualParts or {}) do
        if visualPart.deformation ~= nil then
            local raisedPart = visualPart.rmsRaisedPart
            height = height + (raisedPart ~= nil and RMS_TyreLook.getHubLoss(raisedPart, visualPart) or visualPart.deformation)
        end
    end
    return height
end

---
WheelChock.update = Utils.overwrittenFunction(WheelChock.update, function(self, superFunc, isStowed)
    local wheel, part = self.wheel, self.wheel.physics.rmsPart
    RMS_TrailerHold.standUp(self)
    -- the game deletes a chock without a holder it loads stowed, tied to nothing
    if self.node ~= nil and self.parkingNode == nil and getParent(self.node) ~= wheel.node then
        link(wheel.node, self.node)
    end
    -- the game leaves a stowed chock the height its wheel had when it was last placed
    self.wheelRadiusOffset = getDrawnLoss(wheel)
    if part ~= nil then
        self.wheelRadiusOffset = self.wheelRadiusOffset + part.drop - (part.look ~= nil and part.look.space or 0)
    end
    return superFunc(self, RMS_TrailerHold.getIsStowed(self, isStowed))
end)
