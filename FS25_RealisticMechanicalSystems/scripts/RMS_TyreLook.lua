-- Copyright © 2026 Squallqt. All rights reserved.

---Look of the worn tyres and tracks: lugs shortened, rounded or cut flat, rubber cracked by its age
RMS_TyreLook = {}

local MATERIAL_FILE = "objects/tyres/wornTyre.i3d"
local GAME_SHADER, MUD_SHADER = "data/shaders/vehicleShader.xml", "data/shaders/tireMudShader.xml"
local TYRE_VARIATION, TYRE_VARIATION_UV2 = "tirePressureDeformation", "tirePressureDeformation_vmaskUV2"
local CROWN = 0.004 -- m, height of the middle of the tread over the radius of the wheel
local MIN_DRAWN_HEIGHT = 10 -- mm
local USUAL_SHAPE = { drop = 0.08, width = 0.45, floor = 0.257 }
local USUAL_TRACKS = { [true] = { top = 87, height = 50 }, [false] = { top = 107, height = 42 } } -- mm, rubber or steel
local MUD_FREE_SHARE = 0.5
local RIM_SHARE, RIM_LIMITS = 0.5, { 0.3, 0.75 } -- share of the radius of the tyre
local NO_FLANK = { 0, 0, 0, 0 }
local STEEL_FOOT = -1
local LOST_STEP, ROAD_STEP = 0.0004, 0.03 -- m, share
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
    local function add(node, shape, isPlain)
        local isWorn = false
        for index = 0, getNumOfMaterials(node) - 1 do
            isWorn = isWorn or getWornMaterial(node, index, isPlain) ~= nil
        end
        if isWorn then
            table.insert(nodes, { node = node, shape = shape, isPlain = isPlain })
            isAdded[node] = true
        elseif not isPlain and getHasShaderParameter(node, "mudAmount") then
            table.insert(mudNodes, { node = node, shape = shape })
        end
    end
    for _, tyre in ipairs(part.tyres) do
        for _, node in ipairs(tyre.shape ~= nil and tyre.visualPart.tireNodes or {}) do
            add(node, tyre.shape, false)
        end
        for _, node in ipairs(tyre.shape ~= nil and getShapes(tyre.visualPart.node) or {}) do
            if not isAdded[node] then
                add(node, tyre.shape, true)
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
local function setWornMaterial(node, index, isPlain)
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
        setShaderParameter(node, "morphPos", nil, nil, nil, 0, false, index)
        setShaderParameter(node, "prevMorphPos", nil, nil, nil, 0, false, index)
    end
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
        look = {}
        look.nodes, look.mudNodes = findNodes(part)
        for _, entry in ipairs(look.nodes) do
            for index = 0, getNumOfMaterials(entry.node) - 1 do
                setWornMaterial(entry.node, index, entry.isPlain)
            end
        end
        part.look = look
    elseif math.abs(lost - look.lost) < LOST_STEP and (lost > 0 or look.lost == 0) and math.abs(part.roadShare - look.roadShare) < ROAD_STEP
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
