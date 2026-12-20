-- Copyright © 2026 Squallqt. All rights reserved.

---Machine and implement greasing, an interval's points due together
RMS_Greasing = {}

---Returns the specialization holding the greasing
-- @param table vehicle machine or implement
-- @return table spec specialization holding the greasing
function RMS_Greasing.getSpec(vehicle)
    return vehicle.spec_RealisticMechanicalSystems or vehicle.spec_rmsImplementGreasing
end

---Returns the specialization a player leaves a vehicle out of RMS with, nil on one that has neither grease points nor tyres to follow
-- @param table vehicle vehicle
-- @return table? spec specialization, nil when RMS has nothing to leave out
function RMS_Greasing.getExclusionSpec(vehicle)
    if vehicle.spec_rmsImplementGreasing ~= nil and RMS_Greasing.getTiers(vehicle) == nil
        and (vehicle.spec_rmsTyreWear == nil or #vehicle.spec_rmsTyreWear.parts == 0) then
        return nil
    end
    return RMS_Greasing.getSpec(vehicle)
end

---Returns what an interval counts: worked days, months or bales
-- @param table tier greasing interval
-- @return string unit "day", "months" or "bales"
function RMS_Greasing.getUnit(tier)
    if tier.months ~= nil then
        return "months"
    elseif tier.bales ~= nil then
        return "bales"
    end
    return "day"
end

---Returns an interval in its unit, its hours in worked days
-- @param table tier greasing interval
-- @return integer interval length in its unit
function RMS_Greasing.getInterval(tier)
    local unit = RMS_Greasing.getUnit(tier)
    if unit ~= "day" then
        return tier[unit]
    elseif tier.hours == nil then
        return 1
    end
    return math.max(math.floor(tier.hours / RMS_Config.GREASING.DAY_HOURS + 0.5), 1)
end

---Tells whether a joint type hitches a towed implement
-- @param integer jointType AttacherJoints joint type
-- @return boolean isTowing true for a towing joint
local function getIsTowingJoint(jointType)
    return jointType == AttacherJoints.JOINTTYPE_TRAILER or jointType == AttacherJoints.JOINTTYPE_TRAILERLOW
        or jointType == AttacherJoints.JOINTTYPE_TRAILERSADDLED or jointType == AttacherJoints.JOINTTYPE_TRAILERCAR
        or jointType == AttacherJoints.JOINTTYPE_SEMITRAILER or jointType == AttacherJoints.JOINTTYPE_SEMITRAILERHOOK
        or jointType == AttacherJoints.JOINTTYPE_SEMITRAILERCAR
end

---Returns the wheels of a towed chassis
-- @param table vehicle implement
-- @return integer wheels of its own chassis, 0 when mounted, hooked or set on a carrier
local function getChassisWheels(vehicle)
    local wheels, attachable = vehicle.spec_wheels, vehicle.spec_attachable
    if wheels == nil or #wheels.wheels < 2 or attachable == nil then
        return 0
    end
    for _, joint in ipairs(attachable.inputAttacherJoints) do
        if getIsTowingJoint(joint.jointType) then
            return #wheels.wheels
        end
    end
    return 0
end

---Tells whether a moving tool swings or is pushed by its own ram
-- @param table tool moving tool
-- @return boolean isArm true for an arm
local function getIsArm(tool)
    if tool.rotSpeed ~= nil or tool.rotMax ~= nil then
        return true
    end
    for _, dependent in ipairs(tool.dependentPartData or {}) do
        if dependent.part ~= nil and (dependent.part.numTranslatingParts or 0) > 0 then
            return true
        end
    end
    return false
end

---Returns the arms the cylinders move
-- @param table vehicle implement
-- @return integer arms a cylinder moves, sliding tines not
local function getArmCount(vehicle)
    local count = 0
    for _, tool in ipairs(vehicle.spec_cylindered ~= nil and vehicle.spec_cylindered.movingTools or {}) do
        if getIsArm(tool) then
            count = count + 1
        end
    end
    return count
end

---Returns the larger of the arms and the rams of an implement
-- @param table vehicle implement
-- @return integer arms arms or rams
local function getHydraulicArmCount(vehicle)
    local rams = 0
    for _, part in ipairs(vehicle.spec_cylindered ~= nil and vehicle.spec_cylindered.movingParts or {}) do
        if (part.numTranslatingParts or 0) > 0 then
            rams = rams + 1
        end
    end
    return math.max(getArmCount(vehicle), rams)
end

local LOADER_JOINTS = { "frontloader", "telehandler", "wheelLoader", "skidSteer" }

---Tells whether every hitch of the implement is a loader's
-- @param table vehicle implement
-- @return boolean isLoaderMounted true with loader hitches only
local function getIsLoaderMounted(vehicle)
    local joints = vehicle.spec_attachable.inputAttacherJoints
    for _, joint in ipairs(joints) do
        local isLoaderJoint = false
        for _, name in ipairs(LOADER_JOINTS) do
            isLoaderJoint = isLoaderJoint or joint.jointType == AttacherJoints.jointTypeNameToInt[name]
        end
        if not isLoaderJoint then
            return false
        end
    end
    return #joints > 0
end

---Tells whether the implement asks a PTO speed and hitches to something else than a loader
-- @param table vehicle implement
-- @return boolean hasCardan true when it does
local function getHasCardan(vehicle)
    local powerConsumer = vehicle.spec_powerConsumer
    return powerConsumer ~= nil and powerConsumer.ptoRpm > 0 and not getIsLoaderMounted(vehicle)
end

---Tells whether the implement has a turning animation once turned on and no cardan
-- @param table vehicle implement
-- @return boolean isRotor true when it does
local function getIsHydraulicRotor(vehicle)
    return vehicle.spec_turnOnVehicle ~= nil and not getHasCardan(vehicle)
        and vehicle.xmlFile:hasProperty("vehicle.turnOnVehicle.animationNodes.animationNode(0)")
end

---Tells whether a trailer tips to the left and the right as well as to the rear
-- @param table vehicle trailer
-- @return boolean isThreeWay true for a three-way tipper
local function getIsThreeWayTipper(vehicle)
    local trailer = vehicle.spec_trailer
    if trailer == nil then
        return false
    end
    local left, right = g_i18n:getText("info_tipSideLeft"), g_i18n:getText("info_tipSideRight")
    local hasLeft, hasRight = false, false
    for _, tipSide in ipairs(trailer.tipSides) do
        hasLeft = hasLeft or tipSide.name == left
        hasRight = hasRight or tipSide.name == right
    end
    return hasLeft and hasRight
end

---Tells whether a baler presses small square bales
-- @param table vehicle baler
-- @return boolean isSmall true for small square bales
local function getIsSmallBaler(vehicle)
    local baler = vehicle.spec_baler
    local baleType = baler ~= nil and baler.baleTypes[1] or nil
    return baleType ~= nil and not baleType.isRoundBale and baleType.width <= RMS_Config.GREASING.SMALL_BALE_WIDTH
end

---Returns the build of a rake from its file
-- @param table vehicle rake
-- @return string? build rotors, belts or wheels, nil once closed
-- @return integer count the rotors its file declares
local function getRakeBuild(vehicle)
    local xmlFile = vehicle.xmlFile
    if vehicle.spec_windrower == nil or xmlFile == nil or xmlFile.handle == nil then
        return nil, 0
    end
    local rotors, index = 0, 0
    while hasXMLProperty(xmlFile.handle, string.format("vehicle.windrower.animationNodes.animationNode(%d)", index)) do
        if getXMLString(xmlFile.handle, string.format("vehicle.windrower.animationNodes.animationNode(%d)#class", index)) == "RotationAnimationSpikes" then
            rotors = rotors + 1
        end
        index = index + 1
    end
    local effect = 0
    while hasXMLProperty(xmlFile.handle, string.format("vehicle.windrower.effects.effect(%d)", effect)) do
        local node = 0
        while hasXMLProperty(xmlFile.handle, string.format("vehicle.windrower.effects.effect(%d).effectNode(%d)", effect, node)) do
            local key = string.format("vehicle.windrower.effects.effect(%d).effectNode(%d).motionPathEffect#isPickup", effect, node)
            if getXMLString(xmlFile.handle, key) == "true" then
                return "belts", rotors
            end
            node = node + 1
        end
        effect = effect + 1
    end
    return rotors > 0 and "rotors" or "wheels", rotors
end

local PTO_RATINGS = {
    TEDDERS = 540, LOADERWAGONS = 540, STRAWBLOWERS = 540, FORESTRYWINCHES = 540,
    VEGETABLEHARVESTERS = 540, ONIONPLANTING = 540, BALELOADERS = 540, GRAPETOOLS = 540, WINTEREQUIPMENT = 540,
    FORAGEMIXERS = 540, SLURRYTANKS = 540,
    FORAGEHARVESTERS = 1000, POWERHARROWS = 1000, SPADERS = 1000, VEGETABLEPLANTERS = 1000,
    SEEDERS = 1000, PLANTERS = 1000, MANURESPREADERS = 1000, FORESTRYMULCHERS = 1000,
    FORESTRYSTUMPCUTTERS = 1000, WOODCHIPPERS = 1000, BEETHARVESTERS = 1000, BEETHARVESTERCUTTERS = 1000,
    SLURRYTOOLS = 1000, SLURRYTRANSPORT = 1000, POTATOHARVESTING = 1000
}
local ptoRatings = setmetatable({}, { __mode = "k" })

---Tells whether the implement produces pellets
-- @param table vehicle implement
-- @return boolean isPelletHarvester true when it does
local function getIsPelletHarvester(vehicle)
    for _, unit in ipairs(vehicle.spec_fillUnit ~= nil and vehicle.spec_fillUnit.fillUnits or {}) do
        if unit.supportedFillTypes[FillType.STRAW_PELLETS] and unit.supportedFillTypes[FillType.HAY_PELLETS] then
            return true
        end
    end
    return false
end

---Tells whether the implement cuts beet at discharge
-- @param table vehicle implement
-- @return boolean isBeetChopper true when it does
local function getIsBeetChopper(vehicle)
    for _, node in ipairs(vehicle.spec_dischargeable.dischargeNodes) do
        if node.fillTypeConverter ~= nil and node.fillTypeConverter[FillType.SUGARBEET] ~= nil then
            return true
        end
    end
    return false
end

---Returns the name of the vehicle type without the mod or DLC it comes from
-- @param table vehicle implement
-- @return string typeName vehicle type
local function getTypeName(vehicle)
    return (string.gsub(vehicle.typeName, "^.*%.", ""))
end

---Returns the rating and the implement family
-- @param table vehicle implement
-- @return integer? rpm PTO rating, 540 or 1000, nil when it takes none
-- @return string family implement family
local function resolvePtoRating(vehicle)
    if vehicle.spec_baler ~= nil then
        if vehicle.spec_baleWrapper ~= nil or getTypeName(vehicle) == "cuttingBaler" then
            return 1000, vehicle.spec_baleWrapper ~= nil and "balerWrapper" or "cuttingBaler"
        end
        local baleTypes = vehicle.spec_baler.baleTypes
        if baleTypes[1] == nil then
            return nil, "baler"
        end
        if not baleTypes[1].isRoundBale then
            return getIsSmallBaler(vehicle) and 540 or 1000, "squareBaler"
        end
        return 540, "roundBaler"
    end
    local categories = RMS_Drivetrain.getStoreCategoryNames(vehicle)
    for _, category in ipairs(categories) do
        if category == "AUGERWAGONS" then
            if vehicle.spec_forageWagon ~= nil and vehicle.spec_pickup ~= nil then
                return 540, "forageOverloader"
            end
            if RMS_Utils.hasPtoOutputCapability(vehicle) then
                return 540, "grainBagging"
            end
            for _, unit in ipairs(vehicle.spec_fillUnit ~= nil and vehicle.spec_fillUnit.fillUnits or {}) do
                local types = unit.supportedFillTypes
                if types[FillType.POTATO] and not types[FillType.WHEAT] then
                    return nil, "rootCropOverloader"
                end
            end
            return 1000, "augerWagon"
        elseif category == "MOWERS" then
            local width = RMS_Utils.getWorkingWidth(vehicle)
            if getChassisWheels(vehicle) > 0 then
                return width > 0 and (width >= 5 and 1000 or 540) or nil, "trailedMower"
            end
            return width > 0 and (width >= 5 and 1000 or 540) or nil, "mountedMower"
        elseif category == "WINDROWERS" then
            local build = getRakeBuild(vehicle)
            if build == "belts" then
                return 1000, build
            end
            if build == "rotors" or build == "wheels" then
                return 540, build
            end
            return nil, "unclassifiedRake"
        elseif category == "FERTILIZERSPREADERS" then
            return getChassisWheels(vehicle) == 0 and 540 or 1000, category
        elseif category == "SPRAYERS" then
            return 540, category
        elseif category == "MULCHERS" then
            if getChassisWheels(vehicle) > 0 then
                return 1000, category
            end
            return 540, "mountedMulcher"
        elseif category == "BIGBAGS" then
            return nil, "grainBag"
        elseif category == "ONIONHARVESTING" then
            if getTypeName(vehicle) == "attachableDropHarvester" then
                return 1000, "onionTopper"
            elseif vehicle.spec_combine ~= nil and vehicle.spec_fruitPreparer ~= nil then
                return 1000, "rowCropHarvester"
            elseif getTypeName(vehicle) == "tedderExtended" then
                return 540, "onionLifter"
            end
        elseif category == "BELTS" and getTypeName(vehicle) == "conveyorBeltUnpowered" then
            return 540, "auger"
        elseif category == "BALINGMISC" and getIsPelletHarvester(vehicle) then
            return 1000, "pelletHarvester"
        elseif (category == "TRAILERS" or category == "TRAILERSCHANGINGSYSTEM") and vehicle.spec_dischargeable ~= nil then
            if getIsBeetChopper(vehicle) then
                return nil, "beetChopper"
            end
            return 1000, category
        elseif PTO_RATINGS[category] ~= nil then
            return PTO_RATINGS[category], category
        end
    end
    local consumer = vehicle.spec_powerConsumer
    if RMS_Utils.hasPtoOutputCapability(vehicle) and (consumer == nil or consumer.ptoRpm == 0) then
        return nil, "ptoPassThrough"
    end
    return nil, categories[1] or "unclassified"
end

---Returns the cached rating for each hitch
-- @param table vehicle implement
-- @param boolean? isFront true for the front hitch
-- @return integer? rpm PTO rating, 540 or 1000
-- @return string family implement family
function RMS_Greasing.getImplementPtoRating(vehicle, isFront)
    local rating = ptoRatings[vehicle]
    if rating == nil then
        local rpm, family = resolvePtoRating(vehicle)
        rating = { rpm = rpm, family = family }
        ptoRatings[vehicle] = rating
    end
    if isFront and (rating.family == "mountedMower" or rating.family == "mountedMulcher") then
        return 1000, rating.family
    end
    return rating.rpm, rating.family
end

---Returns the family a category entry gives the implement
-- @param table vehicle implement
-- @param any entry family, or a choice read from the machine
-- @return string|boolean? family greasing family, false or nil for none
local function resolveFamily(vehicle, entry)
    if type(entry) ~= "table" then
        return entry
    elseif entry.byWidth ~= nil then
        local width = RMS_Utils.getWorkingWidth(vehicle)
        if width == 0 and entry.unknown ~= nil then
            return resolveFamily(vehicle, entry.unknown)
        end
        for _, band in ipairs(entry.byWidth) do
            if width <= band[1] then
                return resolveFamily(vehicle, band[2])
            end
        end
        return nil
    elseif entry.trailed ~= nil then
        return resolveFamily(vehicle, getChassisWheels(vehicle) > 0 and entry.trailed or entry.mounted)
    elseif entry.baleLoader ~= nil then
        return vehicle.spec_baleLoader ~= nil and entry.baleLoader or entry.flatbed
    elseif entry.threeWay ~= nil then
        return getIsThreeWayTipper(vehicle) and entry.threeWay or entry.rear
    elseif entry.smallBales ~= nil then
        return getIsSmallBaler(vehicle) and entry.smallBales or entry.bigBales
    elseif entry.belts ~= nil then
        return entry[getRakeBuild(vehicle) or "rotors"]
    elseif entry.pellets ~= nil and getIsPelletHarvester(vehicle) then
        return entry.pellets
    elseif entry.byPto ~= nil then
        local _, family = resolvePtoRating(vehicle)
        return entry.byPto[family]
    elseif entry.rotor ~= nil and getIsHydraulicRotor(vehicle) then
        return entry.rotor
    elseif entry.hydraulic ~= nil then
        return resolveFamily(vehicle, getHydraulicArmCount(vehicle) > 0 and entry.hydraulic or entry.fixed)
    end
    return resolveFamily(vehicle, getArmCount(vehicle) > 0 and entry.moving or entry.fixed)
end

---Returns the rotors of a rake
-- @param table vehicle rake
-- @return integer rotors of a rake, by its width when its file is closed
local function getRakeRotors(vehicle)
    local _, rotors = getRakeBuild(vehicle)
    if rotors > 0 then
        return rotors
    end
    local width = RMS_Utils.getWorkingWidth(vehicle)
    return width > 10.5 and 4 or width > 5 and 2 or 1
end

---Returns the points an interval of the family gives the implement
-- @param table vehicle implement
-- @param table tier interval of the family
-- @param integer wheels wheels of its chassis
-- @param integer arms arms or rams of its cylinders
-- @return integer points of the organs the implement carries
local function getOrganPoints(vehicle, tier, wheels, arms)
    if tier.organ == "chassis" and wheels == 0 or tier.organ == "tandem" and wheels < 4 then
        return 0
    end
    local points = tier.points
    if tier.noticeRows ~= nil then
        local width = RMS_Utils.getWorkingWidth(vehicle)
        local rows = width > 0 and math.min(math.max(math.floor(width / tier.rowWidth + 0.5), 1), tier.noticeRows) or tier.noticeRows
        points = points + (rows - tier.noticeRows) * tier.rowPoints
    end
    if tier.unitWidth ~= nil then
        local width = RMS_Utils.getWorkingWidth(vehicle)
        points = points * (width > 0 and math.max(math.floor(width / tier.unitWidth + 0.5), 1) or tier.units)
    end
    if tier.perRotor ~= nil then
        local rotors = getRakeRotors(vehicle)
        points = tier.organ == "rotors" and rotors < 2 and 0 or points * rotors
    end
    if tier.perWheel ~= nil then
        points = tier.perWheel * wheels
    end
    if tier.perArm ~= nil then
        points = math.min(points, tier.perArm * arms)
    end
    return points
end

---Returns the greasing family of an implement, by its organs when its category gives none
-- @param table vehicle implement
-- @return string|boolean? family greasing family, false or nil for none
local function getImplementFamily(vehicle)
    local C = RMS_Config.GREASING
    local isDriven = getHasCardan(vehicle)
    local wheels, arms = getChassisWheels(vehicle), getHydraulicArmCount(vehicle)
    local entry = RMS_Drivetrain.getCategoryValue(vehicle, C.IMPLEMENT_CATEGORY_FAMILIES)
    if entry ~= nil then
        local family = resolveFamily(vehicle, entry)
        if family == false or family ~= nil and isDriven then
            return family
        end
        for _, tier in ipairs(family ~= nil and C.FAMILIES[family] or {}) do
            if getOrganPoints(vehicle, tier, wheels, arms) > 0 then
                return family
            end
        end
    end
    for specName, family in pairs(C.SPECIALIZATION_FAMILIES) do
        if vehicle[specName] ~= nil then
            return family
        end
    end
    if getIsHydraulicRotor(vehicle) then
        return "IMP_ROTOR_FEEDER"
    elseif wheels > 0 then
        return "IMP_TRAILER"
    elseif arms > 0 then
        return "IMP_LOADER_TOOL"
    elseif isDriven then
        return "IMP_DRIVEN"
    end
end

---Adds an interval, joined to one of the same unit and length
-- @param table tiers intervals
-- @param table tier interval to add
local function addTier(tiers, tier)
    for index, other in ipairs(tiers) do
        if not other.isDriveline and not tier.isDriveline and RMS_Greasing.getUnit(other) == RMS_Greasing.getUnit(tier)
            and RMS_Greasing.getInterval(other) == RMS_Greasing.getInterval(tier) then
            tiers[index] = { points = other.points + tier.points, hours = other.hours, months = other.months, bales = other.bales }
            return
        end
    end
    table.insert(tiers, tier)
end

---Returns the intervals of an implement, its cardan joined, false without points
-- @param table vehicle implement
-- @return table|boolean tiers intervals, false without points
local function getImplementTiers(vehicle)
    local C = RMS_Config.GREASING
    local family = getImplementFamily(vehicle)
    local wheels, arms = getChassisWheels(vehicle), getHydraulicArmCount(vehicle)
    local tiers = {}
    for _, tier in ipairs(family and C.FAMILIES[family] or {}) do
        local points = getOrganPoints(vehicle, tier, wheels, arms)
        if points > 0 then
            addTier(tiers, { points = points, hours = tier.hours, months = tier.months, bales = tier.bales, isDriveline = tier.isDriveline })
        end
    end
    if family and getHasCardan(vehicle) and not C.CARDAN_INCLUDED[family] then
        for _, cardanTier in ipairs(C.CARDAN) do
            local merged = false
            for index, tier in ipairs(tiers) do
                if not merged and RMS_Greasing.getUnit(tier) == RMS_Greasing.getUnit(cardanTier)
                    and RMS_Greasing.getInterval(tier) == RMS_Greasing.getInterval(cardanTier) then
                    tiers[index] = { points = tier.points + cardanTier.points, hours = tier.hours, isDriveline = true }
                    merged = true
                end
            end
            if not merged then
                table.insert(tiers, cardanTier)
            end
        end
    end
    return #tiers > 0 and tiers or false
end

---Returns the greasing intervals, nil without grease points
-- @param table vehicle machine or implement
-- @return table? tiers intervals
function RMS_Greasing.getTiers(vehicle)
    local spec = RMS_Greasing.getSpec(vehicle)
    if spec.greasingTiers == nil then
        local C = RMS_Config.GREASING
        if vehicle.spec_RealisticMechanicalSystems ~= nil then
            local family = RMS_Utils.getIsSelfPropelledMower(vehicle) and "SELF_PROPELLED_MOWER"
                or C.CATEGORY_FAMILIES[RMS_Fluids.getVehicleCategory(vehicle)]
            spec.greasingTiers = family ~= nil and C.FAMILIES[family] or false
        else
            -- late greasing wears an implement through the game's own wear, which a few types lack
            spec.greasingTiers = vehicle.spec_attachable ~= nil and vehicle.spec_wearable ~= nil and getImplementTiers(vehicle)
        end
    end
    return spec.greasingTiers or nil
end

---Returns the greasing state, reset when the intervals changed
-- @param table vehicle machine or implement
-- @return table state due, elapsed and late of each interval, and the worked day
local function getState(vehicle)
    local spec = RMS_Greasing.getSpec(vehicle)
    local tiers = RMS_Greasing.getTiers(vehicle)
    if spec.greasing == nil or #spec.greasing.due ~= #(tiers or {}) then
        spec.greasing = { due = {}, elapsed = {}, late = {}, workedToday = false }
        for index in ipairs(tiers or {}) do
            spec.greasing.due[index], spec.greasing.elapsed[index], spec.greasing.late[index] = 0, 0, 0
        end
    end
    return spec.greasing
end

---Returns the share of joints run dry since the due date
-- @param float lateShare delay as a share of the interval
-- @return float share share of joints run dry
local function getDryShare(lateShare)
    local shape = math.log(math.log(0.9) / math.log(0.99)) / math.log(RMS_Config.GREASING.GREASE_L10_INTERVALS)
    local scale = (-math.log(0.99)) ^ (-1 / shape)
    ---Returns the share of joints dry after a number of intervals
    -- @param float intervals intervals run
    -- @return float share share dry
    local function dry(intervals)
        return 1 - math.exp(-(intervals / scale) ^ shape)
    end
    return (dry(1 + lateShare) - dry(1)) / (1 - dry(1))
end

---Updates the wear factor, the due points and the lubrication level
-- @param table vehicle machine or implement
-- @param boolean? isCounted true once a day, month or bale counted, or a service
local function refresh(vehicle, isCounted)
    local spec = RMS_Greasing.getSpec(vehicle)
    local state, tiers = getState(vehicle), spec.needsGreasing and RMS_Greasing.getTiers(vehicle) or {}
    local duePoints, totalPoints, lateShare, dryPoints = 0, 0, 0, 0
    for index, tier in ipairs(tiers) do
        duePoints = duePoints + state.due[index]
        totalPoints = totalPoints + tier.points
        if state.due[index] > 0 and state.late[index] > 0 then
            local share = state.late[index] / RMS_Greasing.getInterval(tier)
            lateShare = math.max(lateShare, share)
            dryPoints = dryPoints + state.due[index] * getDryShare(share)
        end
    end

    spec.greasingWearFactor = totalPoints > 0 and 1 + dryPoints / totalPoints * (RMS_Config.GREASING.DRY_WEAR_FACTOR - 1) or 1
    local greaseShare = 1 - math.min(lateShare, 1)
    if isCounted or duePoints ~= spec.greasingDuePoints or greaseShare ~= (spec.greaseShare or 1) then
        spec.greasingDuePoints = duePoints
        spec.greaseShare = greaseShare
        if vehicle.spec_RealisticMechanicalSystems ~= nil then
            RealisticMechanicalSystems.raiseRMSDirty(vehicle, RealisticMechanicalSystems.SYNC_GROUP.FIELDCARE)
        elseif vehicle.isServer then
            vehicle:raiseDirtyFlags(spec.dirtyFlag)
        end
    end
end

---Sets up the greasing once the machine's category or the implement's exclusion is known
-- @param table vehicle machine or implement
function RMS_Greasing.initialize(vehicle)
    local implementSpec = vehicle.spec_rmsImplementGreasing
    local isExcluded = implementSpec ~= nil and implementSpec.isUntracked
    RMS_Greasing.getSpec(vehicle).needsGreasing = RMS_Greasing.getTiers(vehicle) ~= nil and not isExcluded
    refresh(vehicle)
end

---Returns how many times faster a late greased vehicle wears
-- @param table vehicle machine or implement
-- @return float factor wear factor
function RMS_Greasing.getWearFactor(vehicle)
    return RMS_Greasing.getSpec(vehicle).greasingWearFactor or 1
end

---Returns done, due on the day points fall due, late once delayed
-- @param table vehicle machine or implement
-- @return string status "done", "due" or "late"
function RMS_Greasing.getStatus(vehicle)
    local spec = RMS_Greasing.getSpec(vehicle)
    if (spec.greasingDuePoints or 0) == 0 then
        return "done"
    end
    return (spec.greaseShare or 1) < 1 and "late" or "due"
end

---Counts a unit: delay on due intervals, run on the others
-- @param table vehicle machine or implement
-- @param string unit day, months or bales
-- @param float amount amount counted
local function advance(vehicle, unit, amount)
    if not RMS_Greasing.getSpec(vehicle).needsGreasing then
        return
    end

    local state = getState(vehicle)
    for index, tier in ipairs(RMS_Greasing.getTiers(vehicle)) do
        local tierUnit = RMS_Greasing.getUnit(tier)
        if state.due[index] > 0 then
            if tierUnit == unit then
                state.late[index] = state.late[index] + amount
            end
        elseif tierUnit == unit then
            state.elapsed[index] = state.elapsed[index] + amount
            local interval = RMS_Greasing.getInterval(tier)
            if state.elapsed[index] >= interval then
                state.due[index] = tier.points
                state.late[index] = state.elapsed[index] - interval
            end
        end
    end
    refresh(vehicle, true)
end

---Marks the day worked, telling the clients once a day
-- @param table vehicle machine or implement
function RMS_Greasing.setWorkedToday(vehicle)
    if RMS_Greasing.getSpec(vehicle).needsGreasing and not getState(vehicle).workedToday then
        getState(vehicle).workedToday = true
        refresh(vehicle, true)
    end
end

---Returns true once the vehicle has worked that day
-- @param table vehicle machine or implement
-- @return boolean isWorked true once worked
function RMS_Greasing.getIsWorkedToday(vehicle)
    return getState(vehicle).workedToday
end

---Returns true while the vehicle itself works, idle not
-- @param table vehicle machine or implement
-- @return boolean isWorking true while it works
function RMS_Greasing.getIsWorking(vehicle)
    local implementSpec = vehicle.spec_rmsImplementGreasing
    if vehicle:doCheckSpeedLimit() or implementSpec ~= nil and implementSpec.isFeeding
        or vehicle.getIsTurnedOn ~= nil and vehicle:getIsTurnedOn()
        or vehicle.getDoConsumePtoPower ~= nil and vehicle:getDoConsumePtoPower()
        or vehicle.spec_leveler ~= nil and vehicle.spec_leveler.lastFillLevelMoved > 0 then
        return true
    end
    for _, tool in ipairs(vehicle.spec_cylindered ~= nil and vehicle.spec_cylindered.movingTools or {}) do
        -- lastAnimSpeed only on animated tools
        if tool.lastRotSpeed ~= 0 or tool.lastTransSpeed ~= 0 or (tool.lastAnimSpeed or 0) ~= 0 then
            return true
        end
    end
    return false
end

---Tells whether an implement rolls behind, a raised tool not
-- @param table child implement
-- @return boolean isTowed true when towed
local function getIsTowed(child)
    return getIsTowingJoint(child:getActiveInputAttacherJoint().jointType)
end

---Tells whether the machine or what follows it works, a header trailer on the road not
-- @param table vehicle machine
-- @return boolean isWorking true while it works
local function getIsMachineWorking(vehicle)
    local isTowing = false
    for _, child in ipairs(vehicle:getChildVehicles()) do
        if RMS_Greasing.getIsWorking(child) then
            return true
        end
        isTowing = isTowing or child ~= vehicle and getIsTowed(child)
    end
    return isTowing and vehicle.spec_turnOnVehicle == nil and vehicle:getLastSpeed() > RMS_Config.GREASING.TOWING_MIN_SPEED
end

---Marks the day worked while the machine or what follows it works
-- @param table vehicle machine
-- @param float engineRunMs running time since last call in ms
function RMS_Greasing.updateMachine(vehicle, engineRunMs)
    if engineRunMs > 0 and RMS_Greasing.getTiers(vehicle) ~= nil and not getState(vehicle).workedToday and getIsMachineWorking(vehicle) then
        RMS_Greasing.setWorkedToday(vehicle)
    end
end

---Counts a month of the calendar against the monthly intervals
-- @param table vehicle machine or implement
function RMS_Greasing.onPeriodChanged(vehicle)
    advance(vehicle, "months", 1)
end

---Counts a bale wrapped against the intervals in bales
-- @param table vehicle wrapper
function RMS_Greasing.onBaleWrapped(vehicle)
    advance(vehicle, "bales", 1)
end

---Returns the interval greasing the driveline of a header
-- @param table vehicle header
-- @return integer? index the interval greasing the driveline of a header
local function getDrivelineTier(vehicle)
    for index, tier in ipairs(RMS_Greasing.getTiers(vehicle) or {}) do
        if tier.isDriveline then
            return index
        end
    end
    return nil
end

---Returns the game hour
-- @return float hour of play since the first day
local function getGameHour()
    local environment = g_currentMission.environment
    return environment.currentMonotonicDay * 24 + environment.dayTime / 3600000
end

---Notes the hour a header turned, its slip clutch kept free
-- @param table header header
function RMS_Greasing.onHeaderTurned(header)
    RMS_Greasing.getSpec(header).headerTurnedHour = getGameHour()
end

---Tells whether a header stood long enough to seize its slip clutch
-- @param table header header
-- @return boolean isSeized true once seized
function RMS_Greasing.getIsLimiterSeized(header)
    local spec = RMS_Greasing.getSpec(header)
    return spec ~= nil and spec.needsGreasing and spec.isLimiterSeized == true
end

---Returns how many times faster a header wears for its greasing
-- @param table header header
-- @return float factor wear factor
function RMS_Greasing.getHeaderWearFactor(header)
    local spec = RMS_Greasing.getSpec(header)
    return spec ~= nil and spec.greasingWearFactor or 1
end

---Seizes the slip clutch of a header left standing, its driveline due
-- @param table vehicle implement
function RMS_Greasing.onHourChanged(vehicle)
    local spec, index = RMS_Greasing.getSpec(vehicle), getDrivelineTier(vehicle)
    if not spec.needsGreasing or index == nil or spec.isLimiterSeized or spec.headerTurnedHour == nil then
        return
    end
    -- SEIZE_DAYS of the calendar, a month lasting the days set per period
    local C = RMS_Config.MACHINE.HEADER_DRIVE
    if getGameHour() - spec.headerTurnedHour > C.SEIZE_DAYS / RMS_Config.MACHINE.DAYS_PER_MONTH * g_currentMission.environment.daysPerPeriod * 24 then
        spec.isLimiterSeized = true
        local state = getState(vehicle)
        state.due[index], state.late[index] = RMS_Greasing.getTiers(vehicle)[index].points, 0
        refresh(vehicle, true)
    end
end

---Frees the slip clutch once the driveline is greased
-- @param table vehicle header
local function releaseLimiter(vehicle)
    local spec, index = RMS_Greasing.getSpec(vehicle), getDrivelineTier(vehicle)
    if spec.isLimiterSeized and index ~= nil and getState(vehicle).due[index] == 0 then
        spec.isLimiterSeized = false
        RMS_Greasing.onHeaderTurned(vehicle)
    end
end

---Counts a worked day against the intervals in days, idle days not
-- @param table vehicle machine or implement
function RMS_Greasing.onDayChanged(vehicle)
    local state = getState(vehicle)
    if RMS_Greasing.getSpec(vehicle).needsGreasing and state.workedToday then
        state.workedToday = false
        advance(vehicle, "day", 1)
    end
end

---Greases the due point of the latest interval
-- @param table vehicle machine or implement
-- @return boolean greased false when no point is due
function RMS_Greasing.greasePoint(vehicle)
    local state, tiers, latest, latestShare = getState(vehicle), RMS_Greasing.getTiers(vehicle) or {}, nil, -1
    for index, tier in ipairs(tiers) do
        local share = state.late[index] / RMS_Greasing.getInterval(tier)
        if state.due[index] > 0 and share > latestShare then
            latest, latestShare = index, share
        end
    end
    if latest == nil then
        return false
    end

    state.due[latest] = state.due[latest] - 1
    if state.due[latest] == 0 then
        state.elapsed[latest], state.late[latest] = 0, 0
    end
    releaseLimiter(vehicle)
    refresh(vehicle)
    return true
end

---Greases every point, as a workshop service does
-- @param table vehicle machine or implement
function RMS_Greasing.greaseAll(vehicle)
    local state = getState(vehicle)
    for index in ipairs(state.due) do
        state.due[index], state.elapsed[index], state.late[index] = 0, 0, 0
    end
    releaseLimiter(vehicle)
    refresh(vehicle, true)
end

---Leaves a share of each interval before its points fall due
-- @param table vehicle machine or implement
-- @param float share 1 just greased, 0 every point due now
function RMS_Greasing.setIntervalLeft(vehicle, share)
    local state = getState(vehicle)
    for index, tier in ipairs(RMS_Greasing.getTiers(vehicle) or {}) do
        state.due[index], state.late[index] = share == 0 and tier.points or 0, 0
        state.elapsed[index] = share == 0 and 0 or (1 - share) * RMS_Greasing.getInterval(tier)
    end
    releaseLimiter(vehicle)
    refresh(vehicle, true)
end

---Returns each interval: points, unit, length, due, run and delay
-- @param table vehicle machine or implement
-- @return table states state of each interval
function RMS_Greasing.getTierStates(vehicle)
    local state, states = getState(vehicle), {}
    for index, tier in ipairs(RMS_Greasing.getTiers(vehicle) or {}) do
        table.insert(states, { points = tier.points, unit = RMS_Greasing.getUnit(tier), interval = RMS_Greasing.getInterval(tier),
            due = state.due[index], elapsed = state.elapsed[index], late = state.late[index] })
    end
    return states
end

-- greasing units from the most frequent: worked days, months, bales
local UNIT_RANK = { day = 1, months = 2, bales = 3 }

---Returns the latest due interval and the next interval in each unit
-- @param table vehicle machine or implement
-- @return table greasing intervals, totals and state of the greasing
function RMS_Greasing.read(vehicle)
    local greasing = { tiers = RMS_Greasing.getTierStates(vehicle), total = RMS_Greasing.getTotalPoints(vehicle),
        due = RMS_Greasing.getDuePoints(vehicle), state = RMS_Greasing.getStatus(vehicle), nextByUnit = {}, progress = 0 }
    -- the most frequent first
    table.sort(greasing.tiers, function(a, b)
        if a.unit ~= b.unit then
            return UNIT_RANK[a.unit] < UNIT_RANK[b.unit]
        end
        return a.interval < b.interval
    end)
    for _, tier in ipairs(greasing.tiers) do
        if tier.due > 0 then
            if greasing.latest == nil or tier.late / tier.interval > greasing.latest.late / greasing.latest.interval then
                greasing.latest = tier
            end
        elseif tier.unit ~= "day" or tier.interval > 1 then
            local nextTier = greasing.nextByUnit[tier.unit]
            if nextTier == nil or tier.interval - tier.elapsed < nextTier.interval - nextTier.elapsed then
                greasing.nextByUnit[tier.unit] = tier
            end
            greasing.progress = math.max(greasing.progress, tier.elapsed / tier.interval)
        end
        if greasing.frequent == nil or UNIT_RANK[tier.unit] < UNIT_RANK[greasing.frequent.unit]
            or tier.unit == greasing.frequent.unit and tier.interval < greasing.frequent.interval then
            greasing.frequent = tier
        end
    end
    return greasing
end

---Formats the next greasing, whichever of its clocks reaches its interval first
-- @param table greasing greasing reading
-- @return string? text time until next greasing, nil with only the daily interval
function RMS_Greasing.formatNext(greasing)
    local nextByUnit = greasing.nextByUnit
    local text
    for _, unit in ipairs({ "day", "months", "bales" }) do
        local tier = nextByUnit[unit]
        if tier ~= nil then
            local amount = RMS_Utils.formatGreasingLeft(tier)
            text = text == nil and amount or string.format(g_i18n:getText("rms_service_either"), text, amount)
        end
    end
    return text
end

---Tells whether the next points fall due soon, none being due
-- @param table greasing reading of read
-- @return boolean isDueSoon true near the end of an interval
function RMS_Greasing.getIsDueSoon(greasing)
    return greasing.due == 0 and greasing.progress >= RMS_Config.MACHINE.DUE_SOON_RATIO
end

---Returns the status of an interval
-- @param table tier interval of read
-- @return string status "done", "due" or "late"
function RMS_Greasing.getTierStatus(tier)
    return tier.due == 0 and "done" or tier.late > 0 and "late" or "due"
end

---Returns the colour of a greasing status
-- @param string status "done", "due" or "late"
-- @return table color rgba color
function RMS_Greasing.getColor(status)
    if status == "late" then
        return RMS_Utils.COLOR.ALERT
    elseif status == "due" then
        return RMS_Breakdowns.COLORS.WARNING
    end
    return RMS_Utils.COLOR.HIGHLIGHT
end

---Formats how often an interval comes back
-- @param table tier interval of read
-- @return string text interval
function RMS_Greasing.formatPeriod(tier)
    if tier.unit == "months" then
        return tier.interval == 1 and g_i18n:getText("rms_fleet_greasing_period_month")
            or string.format(g_i18n:getText("rms_fleet_greasing_period_months"), tier.interval)
    elseif tier.unit == "bales" then
        return string.format(g_i18n:getText("rms_fleet_greasing_period_bales"), tier.interval)
    elseif tier.interval > 1 then
        return string.format(g_i18n:getText("rms_fleet_greasing_period_days"), tier.interval)
    end
    return g_i18n:getText("rms_fleet_greasing_period_day")
end

---Formats how late an interval is
-- @param table tier interval of read
-- @return string text delay
function RMS_Greasing.formatDelay(tier)
    local count = math.ceil(tier.late)
    if tier.unit == "months" then
        return string.format(g_i18n:getText("rms_fleet_months_late"), count)
    elseif tier.unit == "bales" then
        return string.format(g_i18n:getText("rms_fleet_bales_late"), count)
    end
    return string.format(g_i18n:getText(count == 1 and "rms_fleet_day_late" or "rms_fleet_days_late"), count)
end

---Formats the countdown to the next greasing
-- @param string? amount time until next greasing
-- @return string text time left or the daily interval
function RMS_Greasing.formatCountdown(amount)
    return amount ~= nil and string.format(g_i18n:getText("rms_fleet_greasing_in"), amount)
        or g_i18n:getText("rms_fleet_greasing_period_day")
end

---Formats what an interval calls: its points to grease, else the time left before them
-- @param table tier interval of read
-- @return string text points or time left
function RMS_Greasing.formatTier(tier)
    if tier.due > 0 then
        return string.format(g_i18n:getText("rms_fleet_greasing_to_do"), tier.due)
    elseif tier.unit == "day" and tier.interval == 1 then
        return g_i18n:getText("rms_grease_hud_done")
    end
    return RMS_Greasing.formatCountdown(RMS_Utils.formatGreasingLeft(tier))
end

---Reads the condition of an implement and how fast its greasing lets it wear
-- @param table vehicle implement with the game's wear
-- @return table wear condition, percent, factor, rateText and color
function RMS_Greasing.readWear(vehicle)
    local wear = { condition = math.clamp(1 - vehicle:getDamageAmount(), 0, 1), factor = RMS_Greasing.getWearFactor(vehicle) }
    local status = RMS_Greasing.getStatus(vehicle)
    wear.percent = MathUtil.round(wear.condition * 100)
    wear.color = wear.percent == 0 and RMS_Utils.COLOR.ALERT or RMS_Greasing.getColor(status)
    if wear.percent == 0 then
        wear.rateText = g_i18n:getText("rms_fleet_wear_worn_out")
    elseif wear.factor >= 1.5 then
        local decimals = MathUtil.round(wear.factor, 1) < 2 and 1 or 0
        wear.rateText = string.format(g_i18n:getText("rms_fleet_wear_faster"),
            g_i18n:formatNumber(MathUtil.round(wear.factor, decimals), decimals))
    elseif status == "late" then
        wear.rateText = g_i18n:getText("rms_fleet_wear_slightly_faster")
    else
        wear.rateText = g_i18n:getText(status == "due" and "rms_footcheck_status_grease_due" or "rms_fleet_wear_normal")
    end
    return wear
end

---Returns all the grease points of a machine, every interval together
-- @param table vehicle machine or implement
-- @return integer total grease points
function RMS_Greasing.getTotalPoints(vehicle)
    local total = 0
    for _, tier in ipairs(RMS_Greasing.getTiers(vehicle) or {}) do
        total = total + tier.points
    end
    return total
end

---Returns the grease points still to grease
-- @param table vehicle machine or implement
-- @return integer due grease points due
function RMS_Greasing.getDuePoints(vehicle)
    return RMS_Greasing.getSpec(vehicle).greasingDuePoints or 0
end

---Writes "due:elapsed:late" per interval, then the worked day
-- @param table vehicle machine or implement
-- @return string serialized greasing state
function RMS_Greasing.serialize(vehicle)
    local state, parts = getState(vehicle), {}
    for index in ipairs(state.due) do
        table.insert(parts, string.format("%d:%.4f:%.4f", state.due[index], state.elapsed[index], state.late[index]))
    end
    table.insert(parts, state.workedToday and "1" or "0")
    return table.concat(parts, " ")
end

---Reads a saved state, kept only when it matches the machine's intervals
-- @param table vehicle machine or implement
-- @param string? text serialized greasing state
function RMS_Greasing.deserialize(vehicle, text)
    local state, tiers, parts = getState(vehicle), RMS_Greasing.getTiers(vehicle) or {}, {}
    for part in string.gmatch(text or "", "%S+") do
        table.insert(parts, part)
    end
    if #parts ~= #tiers + 1 then
        return
    end

    for index, tier in ipairs(tiers) do
        local due, elapsed, late = string.match(parts[index], "^(%d+):([%d%.]+):([%d%.]+)$")
        if due == nil then
            return
        end
        state.due[index] = math.min(tonumber(due), tier.points)
        state.elapsed[index], state.late[index] = tonumber(elapsed), tonumber(late)
    end
    state.workedToday = parts[#parts] == "1"
    refresh(vehicle)
end
