-- Copyright © 2026 Squallqt. All rights reserved.

---Console commands of the mod, acting on the vehicle the player sits in
RealisticMechanicalSystems.Console = {}
local Console = RealisticMechanicalSystems.Console

---Reads a number from 0 to the highest allowed
-- @param string? word word of the command
-- @param float highest highest number allowed
-- @return float? number nil when the word is not such a number
local function readNumber(word, highest)
    local number = tonumber(word or "")
    if number ~= nil and number >= 0 and number <= highest then
        return number
    end
    return nil
end

---Reads a whole number from 1 to the highest allowed
-- @param string? word word of the command
-- @param integer highest highest number allowed
-- @return integer? number nil when the word is not such a number
local function readRank(word, highest)
    local number = readNumber(word, highest)
    if number ~= nil and number >= 1 and number % 1 == 0 then
        return number
    end
    return nil
end

---Lists the breakdowns the mod has
-- @return string answer one line for each
local function listFaults()
    local lines = {}
    for faultId, definition in pairs(RMS_Breakdowns.DEFINITIONS) do
        local ways = definition.branches ~= nil and string.format(", %d ways", definition.branches) or ""
        table.insert(lines, string.format("%s (%s): %d stages%s", faultId, RMS_Utils.getBreakdownPartName(faultId, nil), #definition.stages, ways))
    end
    table.sort(lines)
    return table.concat(lines, "\n")
end

---Draws a part of the machine that has no breakdown
-- @param table vehicle vehicle
-- @return string? partId part, nil when each has one
local function drawFaultlessPart(vehicle)
    local partIds = {}
    for _, parts in pairs(vehicle.spec_RealisticMechanicalSystems.systemParts) do
        for _, partId in ipairs(parts) do
            if not vehicle:getHasMachineFault(partId) then
                table.insert(partIds, partId)
            end
        end
    end
    return #partIds > 0 and partIds[math.random(#partIds)] or nil
end

---Adds a breakdown, on a part drawn at random without an id
-- @param table vehicle vehicle
-- @param string? id breakdown
-- @param string? stageWord stage
-- @param string? wayWord way the part fails
-- @return string answer answer
local function addFault(vehicle, id, stageWord, wayWord)
    local faultId = id ~= nil and string.upper(id) or drawFaultlessPart(vehicle)
    if faultId == nil then
        return "Error: each part of this machine has its breakdown already"
    end
    local definition = RMS_Breakdowns.DEFINITIONS[faultId]
    if definition == nil then
        return string.format("Error: no breakdown is named %s, see rms_listFaults", faultId)
    elseif not definition.fitsMachine(vehicle) then
        return string.format("Error: %s has no part for %s", vehicle:getFullName(), faultId)
    elseif vehicle:getHasMachineFault(faultId) then
        return string.format("Error: %s is there already, see rms_setFaultStage and rms_removeFault", faultId)
    end

    local stage = readRank(stageWord or "1", #definition.stages)
    if stage == nil then
        return string.format("Error: the stages of %s go from 1 to %d", faultId, #definition.stages)
    end
    local way = readRank(wayWord, definition.branches or 0)
    if wayWord ~= nil and way == nil then
        return string.format("Error: %s fails in %d way(s)", faultId, definition.branches or 1)
    end

    local filter = RMS_Consumables.getFilterOfBreakdown(faultId)
    if filter ~= nil then
        vehicle.spec_RealisticMechanicalSystems[filter.stateKey] = RMS_Config.UPKEEP.FILTER_STAGE_THRESHOLDS[stage]
        RMS_Consumables.syncFilterBreakdowns(vehicle)
    else
        vehicle:addMachineFault(faultId, stage, { branch = way })
    end

    local fault = vehicle:getMachineFaults()[faultId]
    if fault == nil then
        return "Error: a machine lent for a contract takes no breakdown"
    end
    return string.format("%s added to %s, stage %d%s", faultId, vehicle:getFullName(), fault.stage,
        definition.branches ~= nil and string.format(", way %d of %d", fault.branch, definition.branches) or "")
end

---Removes a breakdown, every one without an id, a filter being renewed with its own
-- @param table vehicle vehicle
-- @param string? id breakdown
-- @return string answer answer
local function removeFault(vehicle, id)
    if id == nil then
        RMS_Consumables.renewFilters(vehicle)
        vehicle:removeMachineFaults()
        return string.format("%s has no breakdown left", vehicle:getFullName())
    end

    local faultId = string.upper(id)
    if RMS_Consumables.getFilterOfBreakdown(faultId) ~= nil then
        RMS_Consumables.renewFilters(vehicle, faultId)
    elseif vehicle:getHasMachineFault(faultId) then
        vehicle:removeMachineFaults({ faultId })
    else
        return string.format("Error: %s is not on this machine", faultId)
    end
    return string.format("%s removed from %s", faultId, vehicle:getFullName())
end

---Moves a breakdown to a stage, a stage back or, without a stage, a stage on; every one without an id
-- @param table vehicle vehicle
-- @param string? id breakdown
-- @param string? stageWord stage, or reverse
-- @return string answer one line for each breakdown
local function setFaultStage(vehicle, id, stageWord)
    local faults = vehicle:getMachineFaults()
    local faultIds = { id ~= nil and string.upper(id) or nil }
    if id == nil then
        for faultId in pairs(faults) do
            table.insert(faultIds, faultId)
        end
    elseif faults[faultIds[1]] == nil then
        return string.format("Error: %s is not on this machine", faultIds[1])
    end

    local lines = {}
    for _, faultId in ipairs(faultIds) do
        local fault, count = faults[faultId], #RMS_Breakdowns.DEFINITIONS[faultId].stages
        local from = fault.stage
        local stage = stageWord == nil and from + 1 or stageWord == "reverse" and from - 1 or readRank(stageWord, count)
        if stage == nil then
            return string.format("Error: give reverse or a stage of %s, 1 to %d", faultId, count)
        end
        vehicle:setMachineFaultStage(faultId, stage)
        table.insert(lines, string.format("%s: stage %d, from stage %d", faultId, fault.stage, from))
    end
    return #lines > 0 and table.concat(lines, "\n") or "This machine has no breakdown"
end

---Gives every part of the machine the same wear
-- @param table vehicle vehicle
-- @param string? word condition, 1 for new
-- @return string answer answer
local function setOverallCondition(vehicle, word)
    local condition = readNumber(word, 1)
    if condition == nil then
        return "Error: give a condition from 0 to 1"
    end

    local spec = vehicle.spec_RealisticMechanicalSystems
    for systemId, system in pairs(spec.systems) do
        if system.enabled then
            for _, partId in ipairs(spec.systemParts[systemId]) do
                RealisticMechanicalSystems.setFittedPartWear(spec, partId, 1 - condition)
                spec.partAbuse[partId] = nil
            end
            RealisticMechanicalSystems.refreshSystemCondition(spec, systemId)
        end
    end
    vehicle:refreshOverallCondition()
    return string.format("Parts of %s set to %.3f, machine at %.3f", vehicle:getFullName(), condition, spec.machineCondition)
end

---Sets the wear of one part
-- @param table vehicle vehicle
-- @param string? id part, named by its breakdown
-- @param string? word wear, 1 being the life of the machine
-- @return string answer answer
local function setPartWear(vehicle, id, word)
    local spec = vehicle.spec_RealisticMechanicalSystems
    local partId, partIds, systemId = string.upper(id or ""), {}, nil
    for key, parts in pairs(spec.systemParts) do
        for _, systemPartId in ipairs(parts) do
            table.insert(partIds, systemPartId)
            if systemPartId == partId then
                systemId = key
            end
        end
    end
    if systemId == nil then
        table.sort(partIds)
        return "Error: give a part of this machine: " .. table.concat(partIds, ", ")
    end
    local wear = readNumber(word, math.huge)
    if wear == nil then
        return "Error: give a wear from 0, 1 being the life of the machine"
    end

    RealisticMechanicalSystems.setFittedPartWear(spec, partId, wear)
    spec.partAbuse[partId] = nil
    RealisticMechanicalSystems.refreshSystemCondition(spec, systemId)
    vehicle:refreshOverallCondition()
    return string.format("%s of %s set to a wear of %.2f, risk x%.2f that of a new part", partId, vehicle:getFullName(), wear,
        RMS_Utils.getPartRiskRatio(partId, wear))
end

---Sets the intervals the service clocks have run
-- @param table vehicle vehicle
-- @param string? word intervals, 0 when nil
-- @param string? clockKey clock, every one when nil
-- @return string answer answer
local function setServiceIntervals(vehicle, word, clockKey)
    local intervals = readNumber(word or "0", math.huge)
    if intervals == nil then
        return "Error: give the intervals run, from 0"
    end

    local keys = {}
    for _, clock in ipairs(RealisticMechanicalSystems.SERVICE_CLOCKS) do
        if clockKey == nil or clockKey == clock.key then
            vehicle.spec_RealisticMechanicalSystems[clock.progressKey] = intervals
            if clock.key == "engine" then
                vehicle.spec_RealisticMechanicalSystems.engineOilAge = intervals
            end
            table.insert(keys, clock.key)
        end
    end
    if #keys == 0 then
        return "Error: the clocks are engine, transmission, hydraulic and coolant"
    end
    return string.format("%s at %.2f intervals run: %s", vehicle:getFullName(), intervals, table.concat(keys, ", "))
end

local LEVEL_CIRCUITS = { { "engine", "crankcaseOil" }, { "coolant", "coolant" }, { "transmission", "gearboxOil" }, { "hydraulic", "hydraulicOil" } }

---Sets the level of the fluid circuits, the fluid in them unchanged
-- @param table vehicle vehicle
-- @param string? word level, 1 full
-- @param string? circuitWord engine, transmission, hydraulic or coolant, every one when nil
-- @return string answer answer
local function setFluidLevel(vehicle, word, circuitWord)
    local level = readNumber(word, 1)
    local wanted = circuitWord ~= nil and string.lower(circuitWord) or nil
    local isKnown = wanted == nil
    for _, entry in ipairs(LEVEL_CIRCUITS) do
        isKnown = isKnown or entry[1] == wanted
    end
    if level == nil or not isKnown then
        return "Error: give a level from 0 to 1, then engine, transmission, hydraulic, coolant or nothing for all"
    end

    local spec = vehicle.spec_RealisticMechanicalSystems
    local names, done = {}, {}
    for _, entry in ipairs(LEVEL_CIRCUITS) do
        local sump = RMS_Fluids.getSumpCircuit(vehicle, entry[2])
        local capacity = RMS_Fluids.getCapacity(vehicle, sump)
        if (wanted == nil or wanted == entry[1]) and capacity > 0 and not done[sump] then
            done[sump] = true
            spec[RMS_Fluids.CIRCUITS[sump].levelKey] = level
            table.insert(names, string.format("%s %.1f of %.1f L%s", entry[1], level * capacity, capacity,
                sump ~= entry[2] and ", the gearbox sump" or ""))
        end
    end
    if #names == 0 then
        return string.format("Error: %s has no such fluid", vehicle:getFullName())
    end
    return string.format("%s at %.2f: %s", vehicle:getFullName(), level, table.concat(names, ", "))
end

---Sets the greasing left on the machine and on its implements
-- @param table vehicle vehicle
-- @param string? word share of the intervals left
-- @return string answer one line for each machine greased
local function setGreasing(vehicle, word)
    local share = readNumber(word, 1)
    if share == nil then
        return "Error: give a share from 0 to 1"
    end

    local lines = {}
    for _, child in ipairs(vehicle:getChildVehicles()) do
        local spec = RMS_Greasing.getSpec(child)
        if spec ~= nil and spec.needsGreasing then
            RMS_Greasing.setIntervalLeft(child, share)
            table.insert(lines, string.format("%s: greasing at %.2f, %d points due", child:getFullName(), share, RMS_Greasing.getDuePoints(child)))
        end
    end
    return #lines > 0 and table.concat(lines, "\n") or "Error: nothing to grease here"
end

---Sets the clogging of the radiator and of the air filter
-- @param table vehicle vehicle
-- @param string? word clogging
-- @param string? part radiator or airfilter, both when nil
-- @return string answer answer
local function setClogging(vehicle, word, part)
    local clogging = readNumber(word, 1)
    part = part ~= nil and string.lower(part) or nil
    if clogging == nil or (part ~= nil and part ~= "radiator" and part ~= "airfilter") then
        return "Error: give a clogging from 0 to 1, then radiator, airfilter or nothing for both"
    end

    local spec = vehicle.spec_RealisticMechanicalSystems
    local names = {}
    if spec.blowOutApplies and part ~= "airfilter" then
        spec.radiatorDirt = clogging
        table.insert(names, "radiator")
    end
    if spec.blowOutApplies and part ~= "radiator" and not spec.isElectricMachine then
        spec.airFilterDirt = clogging
        spec.airFilterResidue = clogging * RMS_Config.UPKEEP.AIR_FILTER_BLOWOUT_RESIDUE_SHARE
        table.insert(names, "air filter")
    end
    if #names == 0 then
        return string.format("Error: nothing of the kind clogs on %s", vehicle:getFullName())
    end
    return string.format("%s clogged at %.2f: %s", vehicle:getFullName(), clogging, table.concat(names, ", "))
end

---Sets the soot of the particulate filter
-- @param table vehicle vehicle
-- @param string? word soot, 1 calling a regeneration
-- @return string answer answer
local function setSoot(vehicle, word)
    local highest = RMS_Config.EXHAUST.PARTICULATE_FILTER.SERVICE_LEVEL
    local soot = readNumber(word, highest)
    if soot == nil then
        return string.format("Error: give a soot level from 0 to %.2f", highest)
    end
    local spec = vehicle.spec_RealisticMechanicalSystems
    if not spec.hasParticulateFilter then
        return string.format("Error: %s has no particulate filter", vehicle:getFullName())
    end
    spec.fuelReading.particulateFilterLevel = soot
    return string.format("Particulate filter of %s at %.2f of soot", vehicle:getFullName(), soot)
end

local TYRE_PLACES = { front = true, rear = true, support = true, towed = true, left = true, right = true }

---Tells what is left of the tread of a tyre or track
-- @param table _vehicle vehicle
-- @param table part tyre or track
-- @return string text tread left
local function describeTread(_vehicle, part)
    return string.format("%s %.0f%% left", part.key, (1 - RMS_TyreWear.getTreadLost(part)) * 100)
end

---Tells the pressure of the tyres of a wheel
-- @param table vehicle vehicle
-- @param table part tyre or track
-- @return string text pressure of each tyre, the one of roads and its hole
local function describeAir(vehicle, part)
    local texts = {}
    for _, tyre in ipairs(part.hasAir and part.tyres or {}) do
        local pressure = RMS_TyreAir.getPressure(vehicle, part, tyre)
        table.insert(texts, pressure == nil and "not weighed yet" or string.format("%.2f bar, %.1f on roads%s", pressure, tyre.roadPressure,
            tyre.isRuined and ", driven flat" or tyre.leak ~= nil and ", leaking" or ""))
    end
    return string.format("%s %s", part.key, #texts > 0 and table.concat(texts, " and ") or "without air")
end

---Runs a function on the tyres and tracks an order names, on the machine and on what it tows
-- @param table vehicle vehicle
-- @param string? place front, rear, support, towed, left or right, several joined by a dash, every one when nil
-- @param function change called with a vehicle and each of its tyres and tracks
-- @param function? describe called with a vehicle and a tyre or track changed, returns what the answer tells of it, its tread when nil
-- @return string answer one line for each vehicle changed
local function changeTyres(vehicle, place, change, describe)
    local wanted = {}
    for word in string.gmatch(place or "", "[^%-]+") do
        if not TYRE_PLACES[word] then
            return "Error: the places are front, rear, support, towed, left and right, joined by a dash (front-left), nothing for all"
        end
        wanted[word] = true
    end
    local lines, namesAxle = {}, wanted.front or wanted.rear or wanted.support
    for _, child in ipairs(vehicle:getChildVehicles()) do
        local isOwn = child == vehicle
        if RMS_TyreWear.getIsFollowed(child) and (place == nil or isOwn ~= (wanted.towed == true)) then
            local names = {}
            for _, part in ipairs(child.spec_rmsTyreWear.parts) do
                if (not namesAxle or wanted[part.position]) and (wanted.left == wanted.right or wanted[part.side > 0 and "left" or "right"]) then
                    change(child, part)
                    table.insert(names, (describe or describeTread)(child, part))
                end
            end
            RMS_TyreWear.share(child)
            if #names > 0 then
                table.insert(lines, string.format("%s: %s", child:getFullName(), table.concat(names, ", ")))
            end
        end
    end
    return #lines > 0 and table.concat(lines, "\n") or "Error: no tyre or track of the kind here"
end

---Sets the tread gone from the tyres and tracks
-- @param table vehicle vehicle
-- @param string? word share of the tread gone, 1 when smooth
-- @param string? place front, rear, support, towed, left or right, several joined by a dash, every one when nil
-- @param string? roadWord share of the wear taken on roads
-- @return string answer answer
local function setTyreWear(vehicle, word, place, roadWord)
    local treadLost, roadShare = readNumber(word, 1), readNumber(roadWord, 1)
    if treadLost == nil or roadWord ~= nil and roadShare == nil then
        return "Error: give the tread gone from 0 (new) to 1 (smooth), then front, rear, support, towed, left or right, then the share worn on roads from 0 to 1"
    end
    return changeTyres(vehicle, place, function(_, part)
        part.wear = treadLost / (1 - part.wornShare)
        part.roadShare = roadShare or part.roadShare
    end)
end

---Sets the age of the rubber of the tyres and tracks
-- @param table vehicle vehicle
-- @param string? word age in years
-- @param string? place front, rear, support, towed, left or right, several joined by a dash, every one when nil
-- @return string answer answer
local function setTyreAge(vehicle, word, place)
    local years = readNumber(word, 50)
    if years == nil then
        return "Error: give an age in years, from 0"
    end
    return changeTyres(vehicle, place, function(child, part)
        part.fittedAge = math.floor(child.age - years * Environment.PERIODS_IN_YEAR)
    end)
end

---Sets the pressure of the tyres, those Variable Tire Pressure sets left to it
-- @param table vehicle vehicle
-- @param string? word pressure in bar, road or field
-- @param string? place front, rear, support, towed, left or right, several joined by a dash, every one when nil
-- @return string answer answer
local function setTyreAir(vehicle, word, place)
    local pressure = readNumber(word, 10)
    if pressure == nil and word ~= "road" and word ~= "field" then
        return "Error: give a pressure in bar, or road, or field, then front, rear, support, towed, left or right"
    end
    return changeTyres(vehicle, place, function(child, part)
        for _, tyre in ipairs(part.hasAir and part.tyres or {}) do
            if tyre.roadPressure ~= nil and not RMS_TyreAir.getIsSetFromCab(child, part) then
                local wanted = pressure or word == "road" and tyre.roadPressure or tyre.fieldPressures[1]
                RMS_TyreAir.addAir(child, part, tyre, wanted - RMS_TyreAir.getPressure(child, part, tyre))
            end
        end
    end, describeAir)
end

---Makes a hole in the tyres, or makes them whole again
-- @param table vehicle vehicle
-- @param string? word slow, fast or none
-- @param string? place front, rear, support, towed, left or right, several joined by a dash, every one when nil
-- @return string answer answer
local function setPuncture(vehicle, word, place)
    local LEAK = RMS_TyreAir.LEAK
    local leak = word == "slow" and LEAK.TREAD or word == "fast" and LEAK.STONE or nil
    if leak == nil and word ~= "none" then
        return "Error: give slow, fast or none, then front, rear, support, towed, left or right"
    end
    return changeTyres(vehicle, place, function(child, part)
        for _, tyre in ipairs(part.hasAir and part.tyres or {}) do
            if leak == nil then
                RMS_TyreAir.closeHole(child, part, tyre, false)
                RMS_TyreAir.setRoadPressure(part, tyre)
                tyre.isRuined = false
            elseif tyre.roadPressure ~= nil then
                RMS_TyreAir.puncture(child, part, tyre, leak)
            end
        end
    end, describeAir)
end

local COMMANDS = {
    rms_listFaults = { run = listFaults, needsVehicle = false, help = "", description = "Lists the breakdowns of the mod" },
    rms_addFault = { run = addFault, needsVehicle = true, help = "[id]; [stage]; [way]",
        description = "Adds a breakdown, on a random part without an id" },
    rms_removeFault = { run = removeFault, needsVehicle = true, help = "[id]", description = "Removes a breakdown, or all of them" },
    rms_setFaultStage = { run = setFaultStage, needsVehicle = true, help = "[id]; [stage|reverse]",
        description = "Moves a breakdown to a stage, or a stage on" },
    rms_setOverallCondition = { run = setOverallCondition, needsVehicle = true, help = "condition (0-1)",
        description = "Wears every part alike" },
    rms_setPartWear = { run = setPartWear, needsVehicle = true, help = "id; wear", description = "Sets the wear of a part, 1 being the life of the machine" },
    rms_setServiceIntervals = { run = setServiceIntervals, needsVehicle = true,
        help = "[intervals]; [engine|transmission|hydraulic|coolant]", description = "Sets the service intervals run since the last service" },
    rms_setFluidLevel = { run = setFluidLevel, needsVehicle = true, help = "level (0-1); [engine|transmission|hydraulic|coolant]",
        description = "Sets the level of the fluids, the fluid in them unchanged: 1 full, 0.85 at the minimum mark" },
    rms_setGreasing = { run = setGreasing, needsVehicle = true, help = "share (0-1)",
        description = "Sets the greasing left on the machine and its implements" },
    rms_setClogging = { run = setClogging, needsVehicle = true, help = "clogging (0-1); [radiator|airfilter]",
        description = "Clogs the radiator and the air filter" },
    rms_setTyreWear = { run = setTyreWear, needsVehicle = true, help = "tread gone (0-1); [front|rear|support|towed|left|right, as front-left]; [road share (0-1)]",
        description = "Sets the tread gone from the tyres and tracks: 0 new, 0.75 to replace, 1 fully smooth" },
    rms_setTyreAge = { run = setTyreAge, needsVehicle = true, help = "years; [front|rear|support|towed|left|right, as front-left]",
        description = "Sets the age of the rubber, cracking from 10 to 14 years, 7 to 10 on a harvester" },
    rms_setTyreAir = { run = setTyreAir, needsVehicle = true, help = "bar|road|field; [front|rear|support|towed|left|right, as front-left]",
        description = "Sets the pressure of the tyres: in bar, the one of roads, or the lowest one of fields" },
    rms_setPuncture = { run = setPuncture, needsVehicle = true, help = "slow|fast|none; [front|rear|support|towed|left|right, as front-left]",
        description = "Makes a hole in the tyres: slow empties them in ten hours, fast in minutes and cannot be repaired, none makes them whole" },
    rms_setSoot = { run = setSoot, needsVehicle = true, help = "soot (0-1.44)", description = "Sets the soot of the particulate filter, 1 calling a regeneration" }
}

---Runs a command on a vehicle, its RMS state then shared with the players, on the server
-- @param string name command
-- @param table vehicle vehicle
-- @param string words words typed after the command
-- @return string answer answer
function Console.execute(name, vehicle, words)
    local arguments = {}
    for word in string.gmatch(words, "%S+") do
        table.insert(arguments, word)
    end
    local answer = COMMANDS[name].run(vehicle, unpack(arguments))
    RealisticMechanicalSystems.raiseRMSDirty(vehicle, RealisticMechanicalSystems.SYNC_GROUP_ALL)
    return answer
end

---Runs a command typed by the player, or sends it to the server
-- @param string name command
-- @param string words words typed after it
-- @return string? answer answer, nil when the server gives it
local function call(name, words)
    if not COMMANDS[name].needsVehicle then
        return COMMANDS[name].run()
    end
    local vehicle = g_localPlayer ~= nil and g_localPlayer:getCurrentVehicle() or nil
    if vehicle == nil or vehicle.spec_RealisticMechanicalSystems == nil then
        return "Error: sit in a machine RMS follows"
    elseif g_currentMission:getIsServer() then
        return Console.execute(name, vehicle, words)
    elseif not g_currentMission.isMasterUser then
        return "Error: only an admin can use this command"
    end
    g_client:getServerConnection():sendEvent(RMS_ConsoleCommandEvent.new(words, name, vehicle))
    return nil
end

for name, command in pairs(COMMANDS) do
    Console[name] = function(_, ...)
        return call(name, table.concat({ ... }, " "))
    end
    addConsoleCommand(name, command.description, name, Console, command.help)
end
