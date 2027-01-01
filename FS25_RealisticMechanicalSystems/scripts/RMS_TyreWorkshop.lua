-- Copyright © 2026 Squallqt. All rights reserved.

---State, replacement and value of the tyres and tracks of a vehicle
RMS_TyreWorkshop = {}

RMS_TyreWorkshop.FRONT = "rms_tyre_order_front"
RMS_TyreWorkshop.REAR = "rms_tyre_order_rear"
RMS_TyreWorkshop.SINGLE = "rms_tyre_name"
RMS_TyreWorkshop.SUPPORT = "rms_tyre_name_support"
RMS_TyreWorkshop.ALL = "rms_tyre_order_all"
RMS_TyreWorkshop.SIDES = { "left", "middle", "right" }

RMS_TyreWorkshop.JOB = { NEW = "rms_tyre_job_new", USED = "rms_tyre_job_used", REPAIR = "rms_tyre_job_repair", PRESSURE = "rms_tyre_job_pressure" }
RMS_TyreWorkshop.JOB_ORDER = { RMS_TyreWorkshop.JOB.NEW, RMS_TyreWorkshop.JOB.USED, RMS_TyreWorkshop.JOB.REPAIR, RMS_TyreWorkshop.JOB.PRESSURE }

local JOB = RMS_TyreWorkshop.JOB
local AXLE_NOTE, LOST_NOTE = "rms_footcheck_hint_tyre_axle", "rms_tyre_order_lost"

RMS_TyreWorkshop.STATUS = {
    GOOD = "rms_footcheck_ok",
    WORN = "rms_footcheck_status_tyre_worn",
    DUE = "rms_footcheck_status_replacement_due",
    CRACKED = "rms_footcheck_status_tyre_cracked",
    SMOOTH = "rms_footcheck_status_tyre_smooth"
}

-- the axles an order may cover alone, as a screen lists them
local AXLE_CHOICES = { RMS_TyreWorkshop.FRONT, RMS_TyreWorkshop.REAR, RMS_TyreWorkshop.SINGLE, RMS_TyreWorkshop.SUPPORT }
local POSITIONS = {
    [RMS_TyreWorkshop.FRONT] = "front", [RMS_TyreWorkshop.REAR] = "rear", [RMS_TyreWorkshop.SINGLE] = "single",
    [RMS_TyreWorkshop.SUPPORT] = "support"
}
local NAME_KEYS = {
    frontTyre = "rms_tyre_name_front", rearTyre = "rms_tyre_name_rear", singleTyre = "rms_tyre_name", supportTyre = "rms_tyre_name_support",
    frontTrack = "rms_track_name_front", rearTrack = "rms_track_name_rear", singleTrack = "rms_track_name"
}
local CENTRE_WIDTH = 0.2 -- m
local TENTHS_HEIGHT = 20 -- mm, new lugs under which a gauge is read to the tenth
local ROAD_CAUSE_SHARE, OTHER_CAUSE_SHARE = 0.6, 0.25
local FINE, WATCH, SETTLE = 0, 1, 2 -- nothing to do, to watch, to settle now
local AIR_STATES = {
    right = { name = "rms_tyre_air_right", level = FINE },
    field = { name = "rms_tyre_air_field", level = FINE },
    low = { name = "rms_tyre_air_low", level = WATCH },
    high = { name = "rms_tyre_air_high", level = WATCH },
    overloaded = { name = "rms_tyre_air_overloaded", level = WATCH },
    leak = { name = "rms_tyre_air_leak", level = SETTLE },
    flat = { name = "rms_tyre_air_flat", level = SETTLE }
}
local PRESSURE_STEP = 0.05 -- bar, half of what a gauge reads
local SENT_UNITS = 100 -- hundredths of a bar, as every player receives a pressure

---Returns the name of a group of tyres or tracks
-- @param string groupName name of the group
-- @return string text name
function RMS_TyreWorkshop.getName(groupName)
    return g_i18n:getText(NAME_KEYS[groupName])
end

---Returns the position of the tyres and tracks an order covers
-- @param string? choice choice of getChoices
-- @return string? position front, rear, single or support, nil for all of them
function RMS_TyreWorkshop.getPosition(choice)
    return POSITIONS[choice or RMS_TyreWorkshop.ALL]
end

---Returns the decimals a screen gives the height of a lug
-- @param float newHeight height of the same lug new (mm)
-- @return integer decimals decimals
local function getDecimals(newHeight)
    return newHeight < TENTHS_HEIGHT and 1 or 0
end

---Returns the status of a tyre or track
-- @param table vehicle vehicle
-- @param table part tyre or track
-- @param table? tyre tyre of the part, the one due first when nil
-- @return string status RMS_TyreWorkshop.STATUS
local function getStatus(vehicle, part, tyre)
    local STATUS, wear = RMS_TyreWorkshop.STATUS, RMS_TyreWear.getWear(part, tyre)
    if wear >= 1 then
        local height = (tyre or part.firstDueTyre or part).height
        local leftHeight = (1 - RMS_TyreWear.getTreadLost(part)) * height
        return MathUtil.round(leftHeight, getDecimals(height)) == 0 and STATUS.SMOOTH or STATUS.DUE
    elseif RMS_TyreWear.getIsCracked(vehicle, part) then
        return STATUS.CRACKED
    end
    return wear >= RMS_Config.MACHINE.DUE_SOON_RATIO and STATUS.WORN or STATUS.GOOD
end

---Returns the height of a lug as a screen shows it
-- @param float height height (mm)
-- @param float newHeight height of the same lug new (mm)
-- @return string text height
local function formatHeight(height, newHeight)
    local decimals = getDecimals(newHeight)
    return g_i18n:formatNumber(MathUtil.round(height, decimals), decimals)
end

---Returns the l10n key of the name of a tyre or track: its place, or its axle past two of them or on two that stand together
-- @param table reading reading of readPart
-- @return string key l10n key
-- @return integer? axle number of the axle its text names, nil for a place
local function getPartNameKey(reading)
    if not reading.part.isSupport and (reading.axleCount > 2 or reading.axleCount == 2 and reading.part.position == "single") then
        return "rms_tyre_axle_" .. reading.side, reading.axle
    end
    if reading.isTrack and reading.side == "middle" then
        return "rms_track_name", nil
    end
    local position = reading.part.position
    local place = position == "single" and "" or position .. "_"
    return (reading.isTrack and "rms_track_place_" or "rms_tyre_place_") .. place .. reading.side, nil
end

---Returns the name of a tyre or track
-- @param table reading reading of readPart
-- @return string text name
local function getPartName(reading)
    local key, axle = getPartNameKey(reading)
    return string.format(g_i18n:getText(key), axle)
end

---Returns the state of a tyre or track in a word
-- @param table reading reading of readPart
-- @return string text state
local function getStatusText(reading)
    return g_i18n:getText(reading.status == RMS_TyreWorkshop.STATUS.GOOD and "rms_tyre_status_good" or reading.status)
end

---Returns what wore a tyre or track the most
-- @param table vehicle vehicle
-- @param table reading reading of readPart
-- @return string cause road, slip, load, pressure, age or hours
local function getCause(vehicle, reading)
    local part = reading.part
    if reading.wear < 1 and RMS_TyreWear.getIsCracked(vehicle, part) then
        return "age"
    end
    -- what a road adds against a field, beside what slip and overload add
    local roadAdded = part.hourWear ~= nil and part.roadShare >= ROAD_CAUSE_SHARE and part.roadShare * (1 - 1 / RMS_Config.TYRES.ROAD_WEAR) or 0
    local cause, share = "hours", 0
    for name, added in pairs({ road = roadAdded, slip = part.slipShare >= OTHER_CAUSE_SHARE and part.slipShare or 0,
        load = part.loadShare >= OTHER_CAUSE_SHARE and part.loadShare or 0,
        pressure = part.pressureShare >= OTHER_CAUSE_SHARE and part.pressureShare or 0 }) do
        if added > share then
            cause, share = name, added
        end
    end
    return cause
end

---Returns what a tyre or track does to the driving
-- @param table vehicle vehicle
-- @param table reading reading of readPart
-- @return string text effect, empty for a support wheel, that drives nothing
local function getEffectText(vehicle, reading)
    if reading.part.isSupport and not RMS_TyreWear.getIsCracked(vehicle, reading.part) then
        return ""
    elseif reading.gripShare <= RMS_Config.TYRES.GRIP.share + 0.05 then
        return g_i18n:getText("rms_tyre_effect_half")
    elseif reading.gripShare < 1 then
        return g_i18n:getText("rms_tyre_effect_less")
    elseif RMS_TyreWear.getIsCracked(vehicle, reading.part) then
        return g_i18n:getText("rms_tyre_effect_cracked")
    end
    return g_i18n:getText(reading.isDue and "rms_tyre_effect_due" or "rms_tyre_effect_none")
end

---Returns a pressure as a gauge reads it, with the tenth the game drops from a whole number
-- @param float pressure pressure (bar)
-- @return string text pressure to the tenth
function RMS_TyreWorkshop.formatPressure(pressure)
    return (string.gsub(string.format("%.1f", pressure), "%.", g_i18n.decimalSeparator))
end

---Returns a speed in the unit of the player
-- @param float speed speed (km/h)
-- @return string text speed
local function formatSpeed(speed)
    return string.format("%d %s", math.floor(g_i18n:getSpeed(speed)), g_i18n:getSpeedMeasuringUnit())
end

---Returns the state of the air of a tyre
-- @param table tyre tyre of RMS_TyreWear
-- @param float pressure pressure as a gauge reads it (bar)
-- @return string state key of AIR_STATES
local function getAirState(tyre, pressure)
    local C = RMS_Config.TYRES.PRESSURE
    if pressure <= 0 then
        return "flat"
    elseif tyre.leak ~= nil then
        return "leak"
    elseif tyre.allowedSpeed ~= nil then
        return "overloaded"
    elseif pressure >= tyre.roadPressure * C.FIELD_SHARE then
        return pressure > tyre.roadPressure * C.HIGH_SHARE and "high" or "right"
    end
    return pressure < tyre.fieldPressures[1] and "low" or "field"
end

---Returns why a tyre is lost, whatever its tread
-- @param table tyre lost tyre of RMS_TyreWear
-- @return string reason ruined by rolling flat, cut, or a leak in rubber too old to be repaired
local function getLossReason(tyre)
    return tyre.isRuined and "ruined" or tyre.leak == RMS_TyreAir.LEAK.STONE and "cut" or "old_leak"
end

---Returns what the air of a tyre does to it, and what to do about it
-- @param table air reading of readAir
-- @param table tyre tyre of RMS_TyreWear
-- @return string? effect effect, nil when its air is right
-- @return string? detail what to do, nil when what wore it tells enough
-- @return string? advice sentence for the air it lacks that the inflation kit does not give, nil on a tyre to repair or fill first
local function getAirTexts(air, tyre)
    local texts = g_i18n
    local advice = air.isBeyondKit and air.pressure < air.road - PRESSURE_STEP and texts:getText("rms_tyre_air_effect_workshop") or nil
    if air.isLost then
        return texts:getText("rms_tyre_air_effect_" .. getLossReason(tyre)), texts:getText("rms_tyre_air_replace")
    elseif tyre.leak ~= nil then
        return texts:getText(air.state == "flat" and "rms_tyre_air_effect_flat_pierced" or "rms_tyre_air_effect_leak"),
            texts:getText("rms_tyre_air_repair")
    elseif air.state == "flat" then
        return texts:getText("rms_tyre_air_effect_flat"), nil
    elseif tyre.isPlugged then
        return texts:getText("rms_tyre_air_effect_plug"), nil, advice
    elseif air.state == "overloaded" then
        return texts:getText("rms_tyre_air_effect_overloaded"), tyre.allowedSpeed > 0
            and string.format(texts:getText("rms_tyre_air_allowed_speed"), formatSpeed(tyre.allowedSpeed)) or texts:getText("rms_tyre_air_unload"),
            advice
    elseif air.state == "high" then
        return air.isPulling and texts:getText("rms_tyre_air_effect_high") or nil, nil
    elseif advice ~= nil then
        return advice, nil, advice
    elseif air.state == "low" or air.state == "field" and not air.isSetFromCab then
        return texts:getText("rms_tyre_air_effect_" .. air.state), nil
    end
    return nil, nil
end

---Reads the air of a tyre
-- @param table vehicle vehicle
-- @param table part tyre of RMS_TyreWear
-- @param table tyre tyre of the part
-- @return table? air pressure, those of roads and fields (bar), state and its level, nil for a tyre without air to follow or not weighed yet
local function readAir(vehicle, part, tyre)
    local pressure = part.hasAir and tyre.roadPressure ~= nil and RMS_TyreAir.getPressure(vehicle, part, tyre) or nil
    if pressure == nil then
        return nil
    end
    local isSetFromCab = RMS_TyreAir.getIsSetFromCab(vehicle, part) and not RMS_TyreAir.getIsBeyondCab(tyre)
    local air = { tyre = tyre, pressure = pressure, state = getAirState(tyre, MathUtil.round(pressure, 1)), road = tyre.roadPressure,
        low = tyre.fieldPressures[1], isLost = RMS_TyreAir.getIsLost(vehicle, part, tyre), isSetFromCab = isSetFromCab,
        isPulling = part.isPulling, isRoadOnly = part.isRoadOnly,
        isBeyondKit = not isSetFromCab and tyre.roadPressure > RMS_Config.TYRES.AIR.INFLATOR_LIMIT }
    air.level = air.isLost and SETTLE or math.max(AIR_STATES[air.state].level, tyre.isPlugged and WATCH or FINE)
    return air
end

---Reads the tyre of a wheel whose air calls for the most, twin tyres each having their own
-- @param table vehicle vehicle
-- @param table part tyre of RMS_TyreWear
-- @return table? air reading of readAir
-- @return boolean isFlat true once no tyre of the wheel has air left
local function readWorstAir(vehicle, part)
    local worst, isFlat = nil, true
    for _, tyre in ipairs(part.tyres) do
        local air = readAir(vehicle, part, tyre)
        if air ~= nil then
            isFlat = isFlat and air.state == "flat"
            if worst == nil or air.level > worst.level or air.level == worst.level and air.pressure < worst.pressure then
                worst = air
            end
        end
    end
    return worst, worst ~= nil and isFlat
end

---Writes the texts of the air of a tyre
-- @param table? air reading of readAir
-- @return table? air reading with its figure, unit, state, pressures of roads and fields (none on road tyres), effect, detail and advice
local function describeAir(air)
    if air == nil then
        return nil
    end
    local state, low, high = AIR_STATES[air.state], unpack(air.tyre.fieldPressures)
    air.text, air.unit = RMS_TyreWorkshop.formatPressure(air.pressure), g_i18n:getText("rms_tyre_air_unit")
    air.name = g_i18n:getText(state.name)
    air.roadText = string.format(g_i18n:getText("rms_tyre_air_road"), RMS_TyreWorkshop.formatPressure(air.road))
    local lowText, highText = RMS_TyreWorkshop.formatPressure(low), RMS_TyreWorkshop.formatPressure(high)
    air.fieldText = not air.isRoadOnly and (lowText == highText and string.format(g_i18n:getText("rms_tyre_air_field_one"), lowText)
        or string.format(g_i18n:getText("rms_tyre_air_field_range"), lowText, highText)) or nil
    air.effect, air.detail, air.advice = getAirTexts(air, air.tyre)
    return air
end

---Returns how much a tyre or track calls for a workshop, its air before its tread
-- @param table reading reading of readPart
-- @return float urgency urgency, 1 once it is due
local function getUrgency(reading)
    return math.max(reading.replacementShare, reading.air ~= nil and reading.air.level or 0)
end

---Reads a tyre or track as the screens show it
-- @param table vehicle vehicle
-- @param table part tyre or track of RMS_TyreWear
-- @param table? tyre tyre of the part looked at, the one due first when nil
-- @return table reading axle, side, wear, status, shares of the tread left and at the replacement, its air, and its texts: label, name,
-- heights, unit, state, detail and effect
function RMS_TyreWorkshop.readPart(vehicle, part, tyre)
    local shownTyre = tyre or part.firstDueTyre
    local wornShare = shownTyre ~= nil and shownTyre.wornShare or part.wornShare
    local left, height = 1 - RMS_TyreWear.getTreadLost(part), shownTyre ~= nil and shownTyre.height or part.height
    local reading = { part = part, axle = part.axle, axleCount = vehicle.spec_rmsTyreWear.axleCount, isTrack = part.isTrack == true,
        side = math.abs(part.side) < CENTRE_WIDTH and "middle" or part.side > 0 and "left" or "right", left = left, wornShare = wornShare,
        wear = RMS_TyreWear.getWear(part, tyre), status = getStatus(vehicle, part, tyre),
        replacementShare = RMS_TyreWear.getReplacementShare(vehicle, part, tyre),
        gripShare = RMS_TyreWear.getGripShare(part),
        label = part.isTrack and "" or RMS_TyreLabel.getText(shownTyre) }
    reading.isDue = reading.replacementShare >= 1
    local air, isFlat = readWorstAir(vehicle, part)
    reading.air, reading.isFlat = describeAir(tyre ~= nil and readAir(vehicle, part, tyre) or air), isFlat
    reading.height, reading.wornHeight = formatHeight(height, height), formatHeight(wornShare * height, height)
    reading.leftHeight, reading.unit = formatHeight(left * height, height), g_i18n:getText("rms_tyre_unit")
    reading.name, reading.statusText = getPartName(reading), getStatusText(reading)
    reading.detail, reading.effect = g_i18n:getText("rms_tyre_cause_" .. getCause(vehicle, reading)), getEffectText(vehicle, reading)
    return reading
end

---Reads the axles of a vehicle from front to rear, each side at its most worn tyre or track, wheels side by side counting as one
-- @param table vehicle vehicle
-- @return table axles readings of the left and of the right of each axle, a wheel in the middle alone under middle, empty without tyre wear
function RMS_TyreWorkshop.readAxles(vehicle)
    local axles = {}
    if not RMS_TyreWear.getIsFollowed(vehicle) then
        return axles
    end
    for _, part in ipairs(vehicle.spec_rmsTyreWear.parts) do
        if part.axle ~= nil then
            local reading = RMS_TyreWorkshop.readPart(vehicle, part)
            local axle = axles[part.axle] or { position = part.position }
            local worst = axle[reading.side]
            if worst == nil or getUrgency(reading) > getUrgency(worst) then
                axle[reading.side] = reading
            end
            axles[part.axle] = axle
        end
    end
    return axles
end

---Returns the title of the tyres and tracks of a vehicle, the tyres a steel track covers left out
-- @param table vehicle vehicle with tyre wear
-- @return string text title
function RMS_TyreWorkshop.getTitle(vehicle)
    local hasTyres, hasTracks = false, false
    for _, part in ipairs(vehicle.spec_rmsTyreWear.parts) do
        hasTracks = hasTracks or part.isTrack
        hasTyres = hasTyres or not part.isTrack and not part.isCovered
    end
    return g_i18n:getText(hasTyres and hasTracks and "rms_machine_state_tyres" or hasTracks and "rms_track_name" or "rms_tyre_name")
end

---Reads the tyres and tracks an order covers, each side at its most worn one
-- @param table vehicle vehicle
-- @param string position front, rear, single or support
-- @return table sides readings of the left, of the right and of a wheel in the middle
-- @return string? name name of the group, nil without any
function RMS_TyreWorkshop.readPosition(vehicle, position)
    local sides, name = {}, nil
    for _, group in ipairs(vehicle.spec_rmsTyreWear.groups) do
        if group.position == position and not group.parts[1].isCovered then
            name = name or RMS_TyreWorkshop.getName(group.name)
            for _, part in ipairs(group.parts) do
                local reading = RMS_TyreWorkshop.readPart(vehicle, part)
                local worst = sides[reading.side]
                if worst == nil or getUrgency(reading) > getUrgency(worst) then
                    sides[reading.side] = reading
                end
            end
        end
    end
    return sides, name
end

---Tells what a check finds on the air of a tyre
-- @param table reading reading of readPart
-- @param function note called with the level of a line, its l10n key and the values of its format
local function noteAir(reading, note)
    local air, name = reading.air, reading.name
    local tyre = air.tyre
    if air.isLost then
        note(SETTLE, "rms_footcheck_hint_tyre_" .. getLossReason(tyre), name)
    elseif tyre.leak ~= nil then
        note(SETTLE, air.state == "flat" and "rms_footcheck_hint_tyre_flat_pierced" or "rms_footcheck_hint_tyre_leak", name)
    elseif air.state == "flat" then
        note(SETTLE, "rms_footcheck_hint_tyre_flat", name)
    elseif air.state == "overloaded" then
        if tyre.allowedSpeed > 0 then
            note(WATCH, "rms_footcheck_hint_tyre_overloaded", name, formatSpeed(tyre.allowedSpeed))
        else
            note(WATCH, "rms_footcheck_hint_tyre_unload", name)
        end
    elseif (air.state == "low" or air.state == "high") and not air.isSetFromCab then
        local suffix = air.state == "high" and "_high" or air.isBeyondKit and "_workshop" or ""
        note(WATCH, "rms_footcheck_hint_tyre_inflate" .. suffix, name, air.text, RMS_TyreWorkshop.formatPressure(air.road))
    end
    if tyre.isPlugged and not air.isLost then
        note(WATCH, "rms_footcheck_hint_tyre_plug", name)
    end
end

---Names the tyres that share a side of an axle: from the middle outwards, up an arm folded upright, or left and right of the middle
-- @param table row readings of readPart, with their place across the vehicle and their reach from its middle
local function nameTwins(row)
    if row[1].side == "middle" then
        for _, reading in ipairs(row) do
            reading.side = reading.across > 0 and "left" or "right"
            reading.name = getPartName(reading)
        end
        return
    end
    table.sort(row, function(a, b)
        return a.reach < b.reach
    end)
    for index, reading in ipairs(row) do
        local place = index == 1 and "inner" or index == #row and "outer" or "middle"
        reading.name = string.format(g_i18n:getText("rms_tyre_twin_" .. place), reading.name)
    end
end

---Reads the air of each tyre of a group, twin tyres under their own names
-- @param table vehicle vehicle
-- @param table group group of RMS_TyreWear
-- @return table readings readings of readPart
-- @return boolean isWhole false with a tyre not weighed yet
local function readGroupAir(vehicle, group)
    local readings, rows, isWhole = {}, {}, true
    for _, part in ipairs(group.parts) do
        for _, tyre in ipairs(part.hasAir and part.tyres or {}) do
            local reading = RMS_TyreWorkshop.readPart(vehicle, part, tyre)
            if reading.air ~= nil and reading.air.tyre == tyre then
                local across, up = localToLocal(tyre.visualPart.node, vehicle.rootNode, 0, 0, 0)
                reading.across, reading.reach = across, MathUtil.vector2Length(across, up)
                table.insert(readings, reading)
                local key = reading.axle .. reading.side
                rows[key] = rows[key] or {}
                table.insert(rows[key], reading)
            else
                isWhole = false
            end
        end
    end
    for _, row in pairs(rows) do
        if #row > 1 then
            nameTwins(row)
        end
    end
    return readings, isWhole
end

---Tells what the cab has to set for a group of tyres: a line for each of its axles, or one for both where they call for the same
-- @param table group group of RMS_TyreWear
-- @param table readings readings of readPart
-- @param function note called with the level of a line, its l10n key and the values of its format
local function noteCabAir(group, readings, note)
    local axles = {}
    for _, reading in ipairs(readings) do
        local air = reading.air
        if air.isSetFromCab then
            local axle, name = axles[#axles], reading.part.cabAxle .. "Tyre"
            if axle == nil or axle.name ~= name then
                axle = { name = name }
                table.insert(axles, axle)
            end
            -- the cab sets an axle for its tyre that calls for the most
            if (air.state == "low" or air.state == "high") and (axle.air == nil or air.road > axle.air.road) then
                axle.air = air
            end
        end
    end
    local first, last = axles[1], axles[2]
    if last ~= nil and first.air ~= nil and last.air ~= nil and first.air.text == last.air.text and first.air.roadText == last.air.roadText then
        table.remove(axles)
    end
    for _, axle in ipairs(axles) do
        if axle.air ~= nil then
            note(WATCH, "rms_footcheck_hint_tyre_inflate_cab", RMS_TyreWorkshop.getName(#axles == 1 and group.name or axle.name), axle.air.text,
                RMS_TyreWorkshop.formatPressure(axle.air.road))
        end
    end
end

---Tells what a check finds on the air of a group of tyres: a line for each tyre, or one for all where they call for the same
-- @param table vehicle vehicle
-- @param table group group of RMS_TyreWear
-- @param function note called with the level of a line, its l10n key and the values of its format
local function noteGroupAir(vehicle, group, note)
    local readings, areAlike = readGroupAir(vehicle, group)
    local fieldReadings = {}
    for _, reading in ipairs(readings) do
        local air = reading.air
        noteAir(reading, note)
        if air.state == "field" and not air.isSetFromCab and not air.isLost then
            table.insert(fieldReadings, reading)
        end
        areAlike = areAlike and air.roadText == readings[1].air.roadText
    end
    noteCabAir(group, readings, note)
    if areAlike and #fieldReadings > 1 and #fieldReadings == #readings then
        note(FINE, "rms_footcheck_hint_tyre_field", RMS_TyreWorkshop.getName(group.name),
            RMS_TyreWorkshop.formatPressure(readings[1].air.road))
        return
    end
    for _, reading in ipairs(fieldReadings) do
        note(FINE, "rms_footcheck_hint_tyre_field", reading.name, RMS_TyreWorkshop.formatPressure(reading.air.road))
    end
end

---Tells what a check finds on the tyres and tracks: their air, a line for each wheel to replace or soon to, then why the worst one wears
-- @param table vehicle vehicle
-- @param table axles readings of readAxles
-- @param function note called with the level of a line, 0 for advice, 1 to watch, 2 to settle now, its l10n key and the values of its format
function RMS_TyreWorkshop.noteRemarks(vehicle, axles, note)
    if not RMS_TyreWear.getIsFollowed(vehicle) then
        return
    end
    local STATUS, worst, isRefitDue = RMS_TyreWorkshop.STATUS, nil, false
    for _, group in ipairs(vehicle.spec_rmsTyreWear.groups) do
        noteGroupAir(vehicle, group, note)
    end
    for _, axle in ipairs(axles) do
        for _, side in ipairs(RMS_TyreWorkshop.SIDES) do
            local reading = axle[side]
            if reading ~= nil and reading.status ~= STATUS.GOOD then
                local name, level = reading.name, reading.isDue and SETTLE or WATCH
                if reading.status == STATUS.CRACKED then
                    note(level, "rms_footcheck_hint_tyre_cracked", name)
                elseif reading.status == STATUS.SMOOTH then
                    note(level, "rms_footcheck_hint_tyre_pattern_gone", name)
                else
                    note(level, reading.isDue and "rms_footcheck_hint_tyre_due" or "rms_footcheck_hint_tyre_soon", name, reading.leftHeight,
                        reading.wornHeight)
                end
                isRefitDue = isRefitDue or reading.isDue
                worst = (worst == nil or reading.replacementShare > worst.replacementShare) and reading or worst
            end
        end
    end
    local cause = worst ~= nil and getCause(vehicle, worst) or nil
    if cause == "road" or cause == "slip" or cause == "load" or cause == "pressure" then
        note(worst.isDue and SETTLE or WATCH, "rms_footcheck_hint_tyre_" .. cause, worst.name)
    end
    if isRefitDue then
        note(FINE, "rms_footcheck_hint_tyre_axle")
    end
end

---Reads a group at its most worn tyre or track, one that lost its air first
-- @param table vehicle vehicle
-- @param table group group of RMS_TyreWear
-- @return table reading name, position, status, isDue and share of its life
function RMS_TyreWorkshop.readGroup(vehicle, group)
    local worst, worstShare, status = nil, -1, nil
    for _, part in ipairs(group.parts) do
        local share, air = RMS_TyreWear.getReplacementShare(vehicle, part), readWorstAir(vehicle, part)
        local airStatus = air ~= nil and air.level == SETTLE and AIR_STATES[air.state].name or nil
        share = airStatus ~= nil and math.max(share, SETTLE) or share
        if share > worstShare or share == worstShare and part.wear > worst.wear then
            worst, worstShare, status = part, share, airStatus
        end
    end
    return { name = RMS_TyreWorkshop.getName(group.name), position = group.position, isTrack = group.isTrack,
        status = status or getStatus(vehicle, worst), isDue = worstShare >= 1, replacementShare = worstShare }
end

---Returns the job the tyres and tracks of a group call for
-- @param table vehicle vehicle
-- @param table group group of RMS_TyreWear
-- @return string? job RMS_TyreWorkshop.JOB, nil when they call for none
local function getGroupJob(vehicle, group)
    local hasRepair, hasLoss, isLow = false, false, false
    for _, part in ipairs(group.parts) do
        hasLoss = hasLoss or RMS_TyreWear.getReplacementShare(vehicle, part) >= 1
        for _, tyre in ipairs(part.tyres) do
            local air = readAir(vehicle, part, tyre)
            if air ~= nil then
                hasLoss = hasLoss or air.isLost
                hasRepair = hasRepair or RMS_TyreAir.getIsRepairable(vehicle, part, tyre)
                isLow = isLow or air.state == "low" or air.state == "high" or air.state == "flat"
            end
        end
    end
    return hasLoss and JOB.NEW or hasRepair and JOB.REPAIR or isLow and JOB.PRESSURE or nil
end

---Reads the groups a player sees, the tyres a steel track covers only once due
-- @param table vehicle vehicle
-- @return table readings readings from front to rear with the job of those due, empty on a vehicle without tyre wear
function RMS_TyreWorkshop.readGroups(vehicle)
    local readings = {}
    if not RMS_TyreWear.getIsFollowed(vehicle) then
        return readings
    end
    for _, group in ipairs(vehicle.spec_rmsTyreWear.groups) do
        local reading = RMS_TyreWorkshop.readGroup(vehicle, group)
        if reading.isDue or not group.parts[1].isCovered then
            reading.job = reading.isDue and getGroupJob(vehicle, group) or nil
            table.insert(readings, reading)
        end
    end
    return readings
end

---Tells whether a workshop has a pressure to set on a tyre, its own or the ones of the cab
-- @param table vehicle vehicle
-- @param table part tyre of RMS_TyreWear
-- @param table tyre tyre of the part
-- @return boolean isOff false for a tyre with a hole and one driven flat
local function getIsPressureOff(vehicle, part, tyre)
    if tyre.roadPressure == nil or tyre.leak ~= nil or tyre.isRuined then
        return false
    end
    local pressure, _, isCabWrong = RMS_TyreAir.getWorkshopPressures(vehicle, part, tyre)
    local gap = MathUtil.round(RMS_TyreAir.getPressure(vehicle, part, tyre) * SENT_UNITS) - MathUtil.round(pressure * SENT_UNITS)
    return isCabWrong or math.abs(gap) >= PRESSURE_STEP * SENT_UNITS
end

---Lists what a job works on in a group
-- @param table vehicle vehicle
-- @param table group group of RMS_TyreWear
-- @param string job RMS_TyreWorkshop.JOB
-- @return table items part and tyre of each, a track without tyre
local function getJobItems(vehicle, group, job)
    local items = {}
    for _, part in ipairs(group.parts) do
        if part.isTrack and job == JOB.NEW then
            table.insert(items, { part = part })
        end
        for _, tyre in ipairs(part.tyres) do
            local isTaken = job == JOB.NEW or job == JOB.USED
            if job == JOB.REPAIR then
                isTaken = part.hasAir and RMS_TyreAir.getIsRepairable(vehicle, part, tyre)
            elseif job == JOB.PRESSURE then
                isTaken = part.hasAir and getIsPressureOff(vehicle, part, tyre)
            end
            if isTaken and not tyre.isCopy then
                table.insert(items, { part = part, tyre = tyre })
            end
        end
    end
    return items
end

---Tells whether an order covers a group
-- @param table vehicle vehicle
-- @param table group group of RMS_TyreWear
-- @param string? choice choice of getChoices
-- @param string job RMS_TyreWorkshop.JOB
-- @return boolean isOrdered true when the job has work on it
local function getIsOrdered(vehicle, group, choice, job)
    local position = RMS_TyreWorkshop.getPosition(choice)
    if position ~= nil and group.position ~= position then
        return false
    end
    -- a tyre under a steel track stays as long as it is good
    return #getJobItems(vehicle, group, job) > 0 and (not group.parts[1].isCovered or RMS_TyreWorkshop.readGroup(vehicle, group).isDue)
end

---Lists the tyres and tracks a job works on
-- @param table vehicle vehicle
-- @param string? choice choice of getChoices
-- @param string job RMS_TyreWorkshop.JOB
-- @return table ordered true by part of RMS_TyreWear
function RMS_TyreWorkshop.readOrderedParts(vehicle, choice, job)
    local ordered = {}
    for _, group in ipairs(vehicle.spec_rmsTyreWear.groups) do
        if getIsOrdered(vehicle, group, choice, job) then
            for _, item in ipairs(getJobItems(vehicle, group, job)) do
                ordered[item.part] = true
            end
        end
    end
    return ordered
end

---Tells whether a job has work on the tyres and tracks of an order
-- @param table vehicle vehicle
-- @param string? choice choice of getChoices
-- @param string? job RMS_TyreWorkshop.JOB, new tyres when nil
-- @return boolean isUseful true when it has
function RMS_TyreWorkshop.getIsJobUseful(vehicle, choice, job)
    for _, group in ipairs(vehicle.spec_rmsTyreWear.groups) do
        if getIsOrdered(vehicle, group, choice, job or JOB.NEW) then
            return true
        end
    end
    return false
end

---Returns the job the tyres of an order call for
-- @param table vehicle vehicle
-- @param string? choice choice of getChoices
-- @return string job RMS_TyreWorkshop.JOB
function RMS_TyreWorkshop.getDefaultJob(vehicle, choice)
    local position, calledJobs = RMS_TyreWorkshop.getPosition(choice), {}
    for _, group in ipairs(vehicle.spec_rmsTyreWear.groups) do
        local job = (position == nil or group.position == position) and getGroupJob(vehicle, group) or nil
        if job ~= nil then
            calledJobs[job] = true
        end
    end
    local job = calledJobs[JOB.NEW] and JOB.NEW or calledJobs[JOB.REPAIR] and JOB.REPAIR or calledJobs[JOB.PRESSURE] and JOB.PRESSURE
        or JOB.NEW
    return RMS_TyreWorkshop.getIsJobUseful(vehicle, choice, job) and job or JOB.NEW
end

---Draws used tyres for an axle
-- @param table axle tyres of the axle
-- @return integer tread tread left on them (%), more than a tyre of this axle is replaced at
local function drawUsedTread(axle)
    local offers, total, wornShare = {}, 0, 0
    for _, part in ipairs(axle) do
        wornShare = math.max(wornShare, part.wornShare)
    end
    for _, offer in ipairs(RMS_Config.TYRES.USED.TREADS) do
        if offer[1] / 100 > wornShare then
            table.insert(offers, offer)
            total = total + offer[2]
        end
    end
    local draw, index = math.random(total) - offers[1][2], 1
    while draw > 0 do
        index = index + 1
        draw = draw - offers[index][2]
    end
    return offers[index][1]
end

---Draws the used tyres a workshop has for each axle without any, on the server
-- @param table vehicle vehicle
function RMS_TyreWorkshop.drawUsedOffers(vehicle)
    for _, group in ipairs(vehicle.spec_rmsTyreWear.groups) do
        for _, axle in ipairs(not group.isTrack and group.axles or {}) do
            local tread = axle[1].usedTread or drawUsedTread(axle)
            for _, part in ipairs(axle) do
                part.usedTread = tread
            end
        end
    end
end

---Reads the used tyres a workshop has for the axle of a tyre
-- @param table vehicle vehicle
-- @param table part tyre of RMS_TyreWear
-- @return table offer tread gone (%), wear, age (months) and share of the price new
local function readUsedOffer(vehicle, part)
    local offer = { lost = 100 - part.usedTread, wear = (1 - part.usedTread / 100) / (1 - part.wornShare) }
    offer.age = RMS_TyreWear.getUsedAge(vehicle, part, offer.wear)
    for _, step in ipairs(RMS_Config.TYRES.USED.PRICES) do
        if part.usedTread >= step[1] then
            offer.priceShare = step[2]
            break
        end
    end
    return offer
end

---Returns an age in years, in months under one
-- @param integer months age (months)
-- @return string text age
function RMS_TyreWorkshop.formatAge(months)
    local years = MathUtil.round(months / Environment.PERIODS_IN_YEAR)
    if years < 1 then
        return RMS_Utils.formatMonths(months)
    end
    return string.format(g_i18n:getText(years == 1 and "rms_tyre_year" or years < 5 and "rms_tyre_years_few" or "rms_tyre_years"), years)
end

---Reads a tyre or track as a job leaves it
-- @param table vehicle vehicle
-- @param table reading reading of readPart
-- @param string job RMS_TyreWorkshop.JOB
-- @return float? left share of its new height, nil when the job leaves its tread as it is
-- @return string? height that height
-- @return string? pressure pressure set (bar), nil when it reads the same after
function RMS_TyreWorkshop.readAfter(vehicle, reading, job)
    local part, air, left, height = reading.part, reading.air, nil, nil
    if job == JOB.NEW then
        left, height = 1, reading.height
    elseif job == JOB.USED and not reading.isTrack then
        left = part.usedTread / 100
        height = formatHeight(left * part.firstDueTyre.height, part.firstDueTyre.height)
    end
    local isSet = air ~= nil and (left ~= nil or job == JOB.REPAIR and RMS_TyreAir.getIsRepairable(vehicle, part, air.tyre)
        or job == JOB.PRESSURE and getIsPressureOff(vehicle, part, air.tyre))
    local getPressure = job == JOB.REPAIR and RMS_TyreAir.getRepairedPressure or RMS_TyreAir.getWorkshopPressures
    local pressure = isSet and RMS_TyreWorkshop.formatPressure((getPressure(vehicle, part, air.tyre))) or nil
    return left, height, pressure ~= nil and pressure ~= air.text and pressure or nil
end

---Returns the axles a vehicle may have refitted
-- @param table vehicle vehicle
-- @return table choices RMS_TyreWorkshop.FRONT, REAR, SINGLE and SUPPORT, those it has, then ALL; ALL alone with one of them
function RMS_TyreWorkshop.getChoices(vehicle)
    local hasTyres, choices = {}, {}
    for _, group in ipairs(vehicle.spec_rmsTyreWear.groups) do
        hasTyres[group.position] = true
    end
    for _, choice in ipairs(AXLE_CHOICES) do
        if hasTyres[POSITIONS[choice]] then
            table.insert(choices, choice)
        end
    end
    if #choices < 2 then
        return { RMS_TyreWorkshop.ALL }
    end
    table.insert(choices, RMS_TyreWorkshop.ALL)
    return choices
end

---Returns the axles that call for work, the most worn one without any
-- @param table vehicle vehicle
-- @return string choice choice of getChoices
function RMS_TyreWorkshop.getDefaultChoice(vehicle)
    local shares = {}
    for _, group in ipairs(vehicle.spec_rmsTyreWear.groups) do
        shares[group.position] = math.max(shares[group.position] or 0, RMS_TyreWorkshop.readGroup(vehicle, group).replacementShare)
    end
    local worst, worstShare, dueCount = nil, -1, 0
    for _, choice in ipairs(AXLE_CHOICES) do
        local share = shares[POSITIONS[choice]]
        if share ~= nil and share > worstShare then
            worst, worstShare = choice, share
        end
        dueCount = dueCount + (share ~= nil and share >= 1 and 1 or 0)
    end
    return (dueCount > 1 or #RMS_TyreWorkshop.getChoices(vehicle) == 1) and RMS_TyreWorkshop.ALL or worst
end

---Returns what a job costs on a tyre or track
-- @param table item part and tyre of getJobItems
-- @param string job RMS_TyreWorkshop.JOB
-- @param float priceShare share of the price new
-- @return float price price of the tyre or track, fitting left out
-- @return float labourHours hours of work
-- @return float hours hours the work lasts
local function getItemCost(item, job, priceShare)
    local C, part = RMS_Config.TYRES, item.part
    if item.tyre == nil then
        local price = part.kind == "RUBBER_TRACK" and C.RUBBER_TRACK_PRICE * part.wheels[1].wheel.physics.width / C.RUBBER_TRACK_WIDTH
            or C.STEEL_TRACK_PRICE * part.beltCount
        return price, C.TRACK_LABOUR * part.beltCount, C.TRACK_LABOUR * part.beltCount / C.TRACK_FITTERS
    elseif job == JOB.PRESSURE then
        local hours = C.AIR.CHECK_MINUTES / 60
        return 0, hours, hours
    end
    local size = item.tyre.visualWheel.radius ^ 2 * item.tyre.visualWheel.width
    local fitting = C.LABOUR.scale * size ^ C.LABOUR.exponent
    if job == JOB.REPAIR then
        return 0, fitting * C.PUNCTURE.REPAIR_LABOUR, fitting * C.PUNCTURE.REPAIR_LABOUR
    end
    return C.PRICE.scale * size ^ C.PRICE.exponent * priceShare, fitting, fitting
end

---Returns what a job costs on a group
-- @param table vehicle vehicle
-- @param table group group of RMS_TyreWear
-- @param string job RMS_TyreWorkshop.JOB
-- @return float price price of the tyres or tracks, fitting left out
-- @return float labourHours hours of work
-- @return float hours hours the work lasts
local function getGroupCost(vehicle, group, job)
    local price, labourHours, hours = 0, 0, 0
    for _, item in ipairs(getJobItems(vehicle, group, job)) do
        local priceShare = job == JOB.USED and readUsedOffer(vehicle, item.part).priceShare or 1
        local itemPrice, itemLabour, itemHours = getItemCost(item, job, priceShare)
        price, labourHours, hours = price + itemPrice, labourHours + itemLabour, hours + itemHours
    end
    return price, labourHours, hours
end

---Returns the hours an order keeps the vehicle
-- @param table vehicle vehicle
-- @param string? choice choice of getChoices
-- @param string? job RMS_TyreWorkshop.JOB, new tyres when nil
-- @return float hours hours
function RMS_TyreWorkshop.getWorkHours(vehicle, choice, job)
    local total = 0
    for _, group in ipairs(vehicle.spec_rmsTyreWear.groups) do
        if getIsOrdered(vehicle, group, choice, job or JOB.NEW) then
            local _, _, hours = getGroupCost(vehicle, group, job or JOB.NEW)
            total = total + hours
        end
    end
    return total
end

---Returns the hours a maintenance spends on the pressure of the tyres
-- @param table vehicle vehicle
-- @return float hours hours, 0 without tyres to check
function RMS_TyreWorkshop.getCheckHours(vehicle)
    local count = 0
    for _, part in ipairs(RMS_TyreWear.getIsFollowed(vehicle) and vehicle.spec_rmsTyreWear.parts or {}) do
        count = count + (part.hasAir and #part.tyres or 0)
    end
    return count * RMS_Config.TYRES.AIR.CHECK_MINUTES / 60
end

---Tells whether a tyre of a vehicle has a hole a maintenance leaves to a repair
-- @param table vehicle vehicle
-- @return boolean isLeaking true with such a tyre
function RMS_TyreWorkshop.getIsLeaking(vehicle)
    for _, part in ipairs(RMS_TyreWear.getIsFollowed(vehicle) and vehicle.spec_rmsTyreWear.parts or {}) do
        for _, tyre in ipairs(part.hasAir and part.tyres or {}) do
            if tyre.leak ~= nil then
                return true
            end
        end
    end
    return false
end

---Sets the pressure of the tyres of a vehicle, those with a hole left as they are, on the server
-- @param table vehicle vehicle
function RMS_TyreWorkshop.setPressures(vehicle)
    if not RMS_TyreWear.getIsFollowed(vehicle) then
        return
    end
    local items = {}
    for _, group in ipairs(vehicle.spec_rmsTyreWear.groups) do
        for _, item in ipairs(getJobItems(vehicle, group, JOB.PRESSURE)) do
            RMS_TyreAir.setRoadPressure(vehicle, item.part, item.tyre)
            table.insert(items, item)
        end
    end
    RMS_TyreAir.setCab(vehicle, items)
    RMS_TyreWear.share(vehicle)
end

---Returns what a job writes in the bill of a group, for its quote
-- @param table vehicle vehicle
-- @param table group group of RMS_TyreWear
-- @param string job RMS_TyreWorkshop.JOB
-- @return string mode job, then the wear and age of used tyres, and their axle past one, or the name and axle of the one tyre repaired
local function getLineMode(vehicle, group, job)
    if job == JOB.USED then
        local fields = { job }
        for _, axle in ipairs(group.axles) do
            local offer = readUsedOffer(vehicle, axle[1])
            table.insert(fields, string.format(#group.axles > 1 and "%d:%d:%d" or "%d:%d", offer.lost, offer.age, axle[1].axle or 0))
        end
        return table.concat(fields, ":")
    end
    local items = getJobItems(vehicle, group, job)
    if job == JOB.REPAIR and #items == 1 then
        local key, axle = getPartNameKey(RMS_TyreWorkshop.readPart(vehicle, items[1].part))
        return string.format("%s:%s:%d", job, key, axle or 0)
    end
    return job
end

---Returns the price of an order, group by group
-- @param table vehicle vehicle
-- @param string? choice choice of getChoices
-- @param string workshopKind workshop
-- @param string? job RMS_TyreWorkshop.JOB, new tyres when nil
-- @return table lines group, mode, parts, labour, hours and price of each line
function RMS_TyreWorkshop.getPriceLines(vehicle, choice, workshopKind, job)
    local lines = {}
    job = job or JOB.NEW
    for _, group in ipairs(vehicle.spec_rmsTyreWear.groups) do
        if getIsOrdered(vehicle, group, choice, job) then
            local price, labourHours = getGroupCost(vehicle, group, job)
            local parts = RealisticMechanicalSystems.getBilledPrice(price)
            local labour = RealisticMechanicalSystems.getLabourPrice(labourHours, workshopKind)
            table.insert(lines, { group = group.name, mode = getLineMode(vehicle, group, job), parts = parts, labour = labour, hours = labourHours,
                price = parts + labour })
        end
    end
    return lines
end

---Returns the lines of a group in a quote
-- @param table line line of getPriceLines, or the one a bill keeps of it
-- @return table quoteGroup label, price and lines
function RMS_TyreWorkshop.getQuoteGroup(line)
    local fields = {}
    for field in string.gmatch(line.mode or JOB.NEW, "[^:]+") do
        table.insert(fields, field)
    end
    local job, group = fields[1], { label = RMS_TyreWorkshop.getName(line.group or line.key), price = line.price, lines = {} }
    if job == JOB.NEW or job == JOB.USED then
        table.insert(group.lines, { kind = "sub", label = g_i18n:getText("rms_tyre_quote_parts"), price = line.parts })
    end
    if job == JOB.USED then
        for index = 2, #fields, 3 do
            local lost, age, axle = tonumber(fields[index]), RMS_TyreWorkshop.formatAge(tonumber(fields[index + 1])), tonumber(fields[index + 2])
            local label = axle ~= nil and string.format(g_i18n:getText("rms_tyre_quote_used_axle"), axle, lost, age)
                or string.format(g_i18n:getText("rms_tyre_quote_used"), lost, age)
            table.insert(group.lines, { kind = "bullet", label = label })
        end
    elseif job == JOB.REPAIR then
        group.label = fields[2] ~= nil and string.format(g_i18n:getText(fields[2]), tonumber(fields[3])) or group.label
        table.insert(group.lines, { kind = "bullet", label = g_i18n:getText("rms_tyre_quote_repair") })
    elseif job == JOB.PRESSURE then
        table.insert(group.lines, { kind = "bullet", label = g_i18n:getText("rms_tyre_quote_pressure") })
    end
    table.insert(group.lines, { kind = "sub", label = RMS_FluidWorkshop.formatLabour(line.hours), price = line.labour })
    return group
end

---Returns the price of an order
-- @param table vehicle vehicle
-- @param string? choice choice of getChoices
-- @param string workshopKind workshop
-- @param string? job RMS_TyreWorkshop.JOB, new tyres when nil
-- @return float price price, call-out left out
function RMS_TyreWorkshop.getPrice(vehicle, choice, workshopKind, job)
    local total = 0
    for _, line in ipairs(RMS_TyreWorkshop.getPriceLines(vehicle, choice, workshopKind, job)) do
        total = total + line.price
    end
    return total
end

---Returns the jobs a workshop may ever do on a vehicle
-- @param table vehicle vehicle
-- @return table jobs RMS_TyreWorkshop.JOB, in the order of the cards
function RMS_TyreWorkshop.getJobs(vehicle)
    local spec, jobs, hasTyres = vehicle.spec_rmsTyreWear, {}, false
    for _, group in ipairs(spec.groups) do
        hasTyres = hasTyres or not group.isTrack
    end
    for _, job in ipairs(RMS_TyreWorkshop.JOB_ORDER) do
        if job == JOB.NEW or job == JOB.USED and hasTyres or (job == JOB.REPAIR or job == JOB.PRESSURE) and spec.hasAir then
            table.insert(jobs, job)
        end
    end
    return jobs
end

---Lists what a job works on in an order
-- @param table vehicle vehicle
-- @param string? choice choice of getChoices
-- @param string job RMS_TyreWorkshop.JOB
-- @return table items items of getJobItems
-- @return table groups groups they belong to
local function getOrderItems(vehicle, choice, job)
    local items, groups = {}, {}
    for _, group in ipairs(vehicle.spec_rmsTyreWear.groups) do
        if getIsOrdered(vehicle, group, choice, job) then
            table.insert(groups, group)
            for _, item in ipairs(getJobItems(vehicle, group, job)) do
                table.insert(items, item)
            end
        end
    end
    return items, groups
end

---Tells why a workshop has no pressure to set on the tyres of an order
-- @param table vehicle vehicle
-- @param string? choice choice of getChoices
-- @return string text reason, empty for an order without air
local function getPressureRefusal(vehicle, choice)
    local position, reason, rank = RMS_TyreWorkshop.getPosition(choice), nil, 0
    for _, part in ipairs(vehicle.spec_rmsTyreWear.parts) do
        for _, tyre in ipairs(part.hasAir and (position == nil or part.position == position) and part.tyres or {}) do
            local isLost = RMS_TyreAir.getIsLost(vehicle, part, tyre)
            local key, keyRank = "rms_tyre_job_pressure_right", 1
            if isLost or tyre.leak ~= nil then
                key, keyRank = isLost and "rms_tyre_job_lost" or "rms_tyre_job_repair_first", isLost and 3 or 2
            end
            if keyRank > rank then
                reason, rank = key, keyRank
            end
        end
    end
    return reason ~= nil and g_i18n:getText(reason) or ""
end

---Reads a job of an order, for its card
-- @param table vehicle vehicle
-- @param string? choice choice of getChoices
-- @param string job RMS_TyreWorkshop.JOB
-- @param function getPrice called with a job, returns its price
-- @return table card isUseful, wear of the tyres it fits (%), nil without any, line under the price and detail at the bottom
function RMS_TyreWorkshop.readJob(vehicle, choice, job, getPrice)
    local texts, items, groups = g_i18n, getOrderItems(vehicle, choice, job)
    local card = { isUseful = #items > 0, line = "", detail = "" }
    if job == JOB.NEW then
        card.wear, card.detail = 0, texts:getText("rms_garage_quality_reference")
    elseif job == JOB.USED and card.isUseful then
        local age = 0
        card.wear = 0
        for _, item in ipairs(items) do
            local offer = readUsedOffer(vehicle, item.part)
            card.wear, age = math.max(card.wear, offer.lost), math.max(age, offer.age)
        end
        card.line = string.format(texts:getText("rms_tyre_job_age"), RMS_TyreWorkshop.formatAge(age))
        card.detail = string.format(texts:getText("rms_tyre_job_delta"),
            "-" .. texts:formatMoney(getPrice(JOB.NEW) - getPrice(JOB.USED), 0, true, false))
    elseif job == JOB.REPAIR then
        card.line = not card.isUseful and texts:getText("rms_tyre_job_repair_none")
            or #items == 1 and getPartName(RMS_TyreWorkshop.readPart(vehicle, items[1].part))
            or #groups == 1 and RMS_TyreWorkshop.getName(groups[1].name) or texts:getText(RMS_TyreWorkshop.ALL)
        card.detail = card.isUseful and texts:getText("rms_tyre_job_repair_same") or ""
    elseif job == JOB.PRESSURE and not card.isUseful then
        card.line = getPressureRefusal(vehicle, choice)
    elseif job == JOB.PRESSURE then
        local pressures, isListed = {}, {}
        for _, item in ipairs(items) do
            local pressure = RMS_TyreWorkshop.formatPressure((select(2, RMS_TyreAir.getWorkshopPressures(vehicle, item.part, item.tyre))))
            if not isListed[pressure] then
                isListed[pressure] = true
                table.insert(pressures, pressure)
            end
        end
        card.line = string.format(texts:getText("rms_tyre_air_road"), table.concat(pressures, " · "))
        card.detail = string.format(texts:getText("rms_tyre_job_minutes"), RMS_Config.TYRES.AIR.CHECK_MINUTES)
    end
    return card
end

---Returns the note under the cards of an order
-- @param string job RMS_TyreWorkshop.JOB
-- @return string text note
function RMS_TyreWorkshop.getOrderNote(job)
    local note, more = g_i18n:getText("rms_tyre_order_result"), (job == JOB.NEW or job == JOB.USED) and AXLE_NOTE or job == JOB.REPAIR and LOST_NOTE
    return more and note .. " " .. g_i18n:getText(more) or note
end

---Does the job of an order, on the server
-- @param table vehicle vehicle
-- @param string? choice choice of getChoices
-- @param string? job RMS_TyreWorkshop.JOB, new tyres when nil
function RMS_TyreWorkshop.fit(vehicle, choice, job)
    job = job or JOB.NEW
    local setItems = {}
    for _, group in ipairs(vehicle.spec_rmsTyreWear.groups) do
        if getIsOrdered(vehicle, group, choice, job) then
            local fitted = nil
            for _, item in ipairs(getJobItems(vehicle, group, job)) do
                if job == JOB.NEW or job == JOB.USED then
                    -- twin tyres follow each other and are fitted together
                    if item.part ~= fitted then
                        RMS_TyreWear.renew(vehicle, item.part, job == JOB.USED and readUsedOffer(vehicle, item.part) or nil)
                        if item.part.hasAir then
                            RMS_TyreAir.reweighSupport(item.part)
                        end
                    end
                    fitted = item.part
                else
                    if job == JOB.REPAIR then
                        RMS_TyreAir.closeHole(vehicle, item.part, item.tyre, false)
                    end
                    RMS_TyreAir.setRoadPressure(vehicle, item.part, item.tyre)
                end
                if job ~= JOB.REPAIR then
                    table.insert(setItems, item)
                end
            end
            for _, part in ipairs(job == JOB.USED and group.parts or {}) do
                part.usedTread = nil
            end
        end
    end
    RMS_TyreAir.setCab(vehicle, setItems)
    RMS_TyreWorkshop.drawUsedOffers(vehicle)
    RMS_TyreWear.share(vehicle)
    g_messageCenter:publish(MessageType.RMS_VEHICLE_RESALE_CHANGED, vehicle)
end

---Returns what the dealer asks for new tyres or tracks of a group
-- @param table vehicle vehicle
-- @param table group group of RMS_TyreWear
-- @return float price price, fitting included
local function getDealerPrice(vehicle, group)
    local price, labourHours = getGroupCost(vehicle, group, JOB.NEW)
    return RealisticMechanicalSystems.getBilledPrice(price)
        + RealisticMechanicalSystems.getLabourPrice(labourHours, RealisticMechanicalSystems.WORKSHOP.DEALER)
end

---Returns what the holes of a vehicle take off its value: the repair of each tyre that takes one, the replacement of each other
-- @param table vehicle vehicle with tyre wear
-- @param boolean isWearPaid true when a worn out tyre is paid as a new one, that needs no repair
-- @return float price price
local function getHolesPrice(vehicle, isWearPaid)
    local total = 0
    for _, part in ipairs(vehicle.spec_rmsTyreWear.parts) do
        local isReplaced = isWearPaid and RMS_TyreWear.getReplacementShare(vehicle, part) >= 1
        for _, tyre in ipairs(part.hasAir and part.tyres or {}) do
            local isLost = RMS_TyreAir.getIsLost(vehicle, part, tyre)
            if isLost or not isReplaced and RMS_TyreAir.getIsRepairable(vehicle, part, tyre) then
                local price, labourHours = getItemCost({ part = part, tyre = tyre }, isLost and JOB.NEW or JOB.REPAIR, 1)
                total = total + RealisticMechanicalSystems.getBilledPrice(price)
                    + RealisticMechanicalSystems.getLabourPrice(labourHours, RealisticMechanicalSystems.WORKSHOP.DEALER)
            end
        end
    end
    return total
end

---Returns the price of the wear of a group, each tyre or track at its own, those replaced for their hole left out
-- @param table vehicle vehicle
-- @param table group group of RMS_TyreWear
-- @param function getShare called with a tyre or track, returns the share of its price its wear takes
-- @return float price price, negative with shares under 0
local function getWearPrice(vehicle, group, getShare)
    local worn, total = 0, 0
    for _, item in ipairs(getJobItems(vehicle, group, JOB.NEW)) do
        local price, labourHours = getItemCost(item, JOB.NEW, 1)
        local cost = price + labourHours * RMS_Config.SERVICES.LABOUR_RATE
        local isLost = item.part.hasAir and RMS_TyreAir.getIsLost(vehicle, item.part, item.tyre)
        worn, total = worn + (isLost and 0 or cost * getShare(item.part)), total + cost
    end
    return worn / total * getDealerPrice(vehicle, group)
end

---Returns the price of the tyres and tracks worn beyond those of an average vehicle of the same hours, and of their holes
-- @param table vehicle vehicle
-- @return float price price, 0 on a vehicle without tyre wear
function RMS_TyreWorkshop.getResaleDeduction(vehicle)
    if not RMS_TyreWear.getIsFollowed(vehicle) then
        return 0
    end
    local deduction = getHolesPrice(vehicle, false)
    for _, group in ipairs(vehicle.spec_rmsTyreWear.groups) do
        deduction = deduction + math.max(getWearPrice(vehicle, group, function(part)
            return math.min(RMS_TyreWear.getReplacementShare(vehicle, part), 1) - RMS_TyreWear.getUsualWear(vehicle, part)
        end), 0)
    end
    return deduction
end

---Returns what the return of a leased vehicle bills for its tyres and tracks, from half their tread gone, and for their holes
-- @param table vehicle vehicle
-- @return float price price, 0 on a vehicle without tyre wear
function RMS_TyreWorkshop.getLeaseCharge(vehicle)
    if not RMS_TyreWear.getIsFollowed(vehicle) then
        return 0
    end
    local charge, freeShare = getHolesPrice(vehicle, true), RMS_Config.TYRES.LEASE_FREE_SHARE
    for _, group in ipairs(vehicle.spec_rmsTyreWear.groups) do
        charge = charge + getWearPrice(vehicle, group, function(part)
            return math.clamp((RMS_TyreWear.getTreadLost(part) - freeShare) / math.max(1 - part.wornShare - freeShare, 0.01), 0, 1)
        end)
    end
    return charge
end

---Tells whether the game's own workshop refits a vehicle: a trailer or an implement RMS wears the tyres of
-- @param table? vehicle vehicle
-- @return boolean isRefitted true for such a vehicle
local function getIsRefittedByGame(vehicle)
    return vehicle ~= nil and vehicle.spec_RealisticMechanicalSystems == nil and RMS_TyreWear.getIsFollowed(vehicle)
        and not RealisticMechanicalSystems.isMissionVehicle(vehicle)
end

---Returns the price of refitting a trailer or an implement
-- @param table vehicle trailer or implement
-- @param string choice choice of getChoices
-- @param string workshopKind workshop
-- @param string job RMS_TyreWorkshop.JOB
-- @return float price price, call-out included
function RMS_TyreWorkshop.getRefitPrice(vehicle, choice, workshopKind, job)
    return RMS_TyreWorkshop.getPrice(vehicle, choice, workshopKind, job) + RealisticMechanicalSystems.getCallOutPrice(workshopKind)
end

---Does a job on a trailer or an implement at once and bills its farm, on the server
-- @param table vehicle trailer or implement
-- @param string choice choice of getChoices
-- @param string workshopKind workshop
-- @param string job RMS_TyreWorkshop.JOB
function RMS_TyreWorkshop.refit(vehicle, choice, workshopKind, job)
    if not getIsRefittedByGame(vehicle) or not RMS_TyreWorkshop.getIsJobUseful(vehicle, choice, job) then
        return
    end
    local farmId, price = vehicle:getOwnerFarmId(), RMS_TyreWorkshop.getRefitPrice(vehicle, choice, workshopKind, job)
    if g_currentMission:getMoney(farmId) < price then
        return
    end
    g_currentMission:addMoney(-price, farmId, MoneyType.VEHICLE_REPAIR, true, true)
    RMS_TyreWorkshop.fit(vehicle, choice, job)
end

---Lets the tyre key press the tyre button while it shows
-- @param table screenInstance workshop screen of the game
local function showTyreKey(screenInstance)
    local button = screenInstance.rmsTyreButton
    if screenInstance.rmsTyreEventId ~= nil then
        g_inputBinding:setActionEventActive(screenInstance.rmsTyreEventId, button ~= nil and button:getIsVisible())
    end
end

---Shows the tyre button of the game's workshop on a trailer or an implement
-- @param table screenInstance workshop screen of the game
-- @param table? vehicle vehicle shown
function RMS_TyreWorkshop.updateScreenButton(screenInstance, vehicle)
    local button = screenInstance.rmsTyreButton
    if button == nil then
        button = screenInstance.repairButton:clone(screenInstance.repairButton.parent)
        button:setText(g_i18n:getText("rms_machine_state_tyres"))
        button:setInputAction(InputAction.RMS_WORKSHOP_TYRES)
        button.onClickCallback = function()
            RMS_TyreWindow.show(screenInstance.vehicle, RMS_Main.getWorkshopType(screenInstance))
        end
        screenInstance.rmsTyreButton = button
    end
    button:setDisabled(false)
    button:setVisible(getIsRefittedByGame(vehicle))
    button.parent:invalidateLayout()
    showTyreKey(screenInstance)
end

---Listens to the tyre key while the workshop screen of the game is open
-- @param table screenInstance workshop screen of the game
function RMS_TyreWorkshop.onScreenOpen(screenInstance)
    local _, eventId = g_inputBinding:registerActionEvent(InputAction.RMS_WORKSHOP_TYRES, RMS_TyreWorkshop, function()
        screenInstance.rmsTyreButton:sendAction()
    end, false, true, false, false)
    g_inputBinding:setActionEventTextVisibility(eventId, false)
    screenInstance.rmsTyreEventId = eventId
    showTyreKey(screenInstance)
end

---Stops listening to the tyre key once the workshop screen closes
-- @param table screenInstance workshop screen of the game
function RMS_TyreWorkshop.onScreenClose(screenInstance)
    g_inputBinding:removeActionEventsByTarget(RMS_TyreWorkshop)
    screenInstance.rmsTyreEventId = nil
end
