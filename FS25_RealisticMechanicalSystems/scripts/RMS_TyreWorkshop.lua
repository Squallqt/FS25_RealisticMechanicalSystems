-- Copyright © 2026 Squallqt. All rights reserved.

---State, replacement and value of the tyres and tracks of a vehicle
RMS_TyreWorkshop = {}

RMS_TyreWorkshop.FRONT = "rms_tyre_order_front"
RMS_TyreWorkshop.REAR = "rms_tyre_order_rear"
RMS_TyreWorkshop.SINGLE = "rms_tyre_name"
RMS_TyreWorkshop.SUPPORT = "rms_tyre_name_support"
RMS_TyreWorkshop.ALL = "rms_tyre_order_all"
RMS_TyreWorkshop.SIDES = { "left", "middle", "right" }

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

---Returns the name of a tyre or track: its place, with the number of its axle past two of them or on two that stand together
-- @param table reading reading of readPart
-- @return string text name
local function getPartName(reading)
    if not reading.part.isSupport and (reading.axleCount > 2 or reading.axleCount == 2 and reading.part.position == "single") then
        return string.format(g_i18n:getText("rms_tyre_axle_" .. reading.side), reading.axle)
    end
    if reading.isTrack and reading.side == "middle" then
        return g_i18n:getText("rms_track_name")
    end
    local position = reading.part.position
    local place = position == "single" and "" or position .. "_"
    return g_i18n:getText((reading.isTrack and "rms_track_place_" or "rms_tyre_place_") .. place .. reading.side)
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
-- @return string cause road, slip, load, age or hours
local function getCause(vehicle, reading)
    local part = reading.part
    if reading.wear < 1 and RMS_TyreWear.getIsCracked(vehicle, part) then
        return "age"
    end
    -- what a road adds against a field, beside what slip and overload add
    local roadAdded = part.hourWear ~= nil and part.roadShare >= ROAD_CAUSE_SHARE and part.roadShare * (1 - 1 / RMS_Config.TYRES.ROAD_WEAR) or 0
    local cause, share = "hours", 0
    for name, added in pairs({ road = roadAdded, slip = part.slipShare >= OTHER_CAUSE_SHARE and part.slipShare or 0,
        load = part.loadShare >= OTHER_CAUSE_SHARE and part.loadShare or 0 }) do
        if added > share then
            cause, share = name, added
        end
    end
    return cause
end

---Returns the hours left to a tyre or track, why it is worn once due
-- @param table vehicle vehicle
-- @param table reading reading of readPart
-- @return string text detail
local function getDetailText(vehicle, reading)
    if not reading.isDue then
        local hours = reading.hoursLeft
        return hours >= 1 and string.format(g_i18n:getText("rms_tyre_hours_left"), MathUtil.round(hours)) or g_i18n:getText("rms_tyre_hours_last")
    end
    return g_i18n:getText("rms_tyre_cause_" .. getCause(vehicle, reading))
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

---Reads a tyre or track as the screens show it
-- @param table vehicle vehicle
-- @param table part tyre or track of RMS_TyreWear
-- @param table? tyre tyre of the part looked at, the one due first when nil
-- @return table reading axle, side, wear, status, shares of the tread left and at the replacement, hours left, and its texts: label, name, heights,
-- unit, state, detail and effect
function RMS_TyreWorkshop.readPart(vehicle, part, tyre)
    local shownTyre = tyre or part.firstDueTyre
    local wornShare = shownTyre ~= nil and shownTyre.wornShare or part.wornShare
    local left, height = 1 - RMS_TyreWear.getTreadLost(part), shownTyre ~= nil and shownTyre.height or part.height
    local reading = { part = part, axle = part.axle, axleCount = vehicle.spec_rmsTyreWear.axleCount, isTrack = part.isTrack == true,
        side = math.abs(part.side) < CENTRE_WIDTH and "middle" or part.side > 0 and "left" or "right", left = left, wornShare = wornShare,
        wear = RMS_TyreWear.getWear(part, tyre), status = getStatus(vehicle, part, tyre),
        replacementShare = RMS_TyreWear.getReplacementShare(vehicle, part, tyre),
        hoursLeft = RMS_TyreWear.getHoursLeft(vehicle, part, tyre), gripShare = RMS_TyreWear.getGripShare(part),
        label = part.isTrack and "" or RMS_TyreLabel.getText(shownTyre) }
    reading.isDue = reading.replacementShare >= 1
    reading.height, reading.wornHeight = formatHeight(height, height), formatHeight(wornShare * height, height)
    reading.leftHeight, reading.unit = formatHeight(left * height, height), g_i18n:getText("rms_tyre_unit")
    reading.name, reading.statusText = getPartName(reading), getStatusText(reading)
    reading.detail, reading.effect = getDetailText(vehicle, reading), getEffectText(vehicle, reading)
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
            if worst == nil or reading.replacementShare > worst.replacementShare then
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
                if worst == nil or reading.replacementShare > worst.replacementShare then
                    sides[reading.side] = reading
                end
            end
        end
    end
    return sides, name
end

---Tells what a check finds on the tyres and tracks: a line for each wheel to replace or soon to, then why the worst one wears
-- @param table vehicle vehicle
-- @param table axles readings of readAxles
-- @param function note called with the reading a line is about, nil for advice, its l10n key and the values of its format
function RMS_TyreWorkshop.noteRemarks(vehicle, axles, note)
    local STATUS, worst, isRefitDue = RMS_TyreWorkshop.STATUS, nil, false
    for _, axle in ipairs(axles) do
        for _, side in ipairs(RMS_TyreWorkshop.SIDES) do
            local reading = axle[side]
            if reading ~= nil and reading.status ~= STATUS.GOOD then
                local name = reading.name
                if reading.status == STATUS.CRACKED then
                    note(reading, "rms_footcheck_hint_tyre_cracked", name)
                elseif reading.status == STATUS.SMOOTH then
                    note(reading, "rms_footcheck_hint_tyre_pattern_gone", name)
                else
                    note(reading, reading.isDue and "rms_footcheck_hint_tyre_due" or "rms_footcheck_hint_tyre_soon", name, reading.leftHeight,
                        reading.wornHeight)
                end
                isRefitDue = isRefitDue or reading.isDue
                worst = (worst == nil or reading.replacementShare > worst.replacementShare) and reading or worst
            end
        end
    end
    local cause = worst ~= nil and getCause(vehicle, worst) or nil
    if cause == "road" or cause == "slip" or cause == "load" then
        note(worst, "rms_footcheck_hint_tyre_" .. cause, worst.name)
    end
    if isRefitDue then
        note(nil, "rms_footcheck_hint_tyre_axle")
    end
end

---Reads a group at its most worn tyre or track
-- @param table vehicle vehicle
-- @param table group group of RMS_TyreWear
-- @return table reading name, position, status, isDue and share of its life
function RMS_TyreWorkshop.readGroup(vehicle, group)
    local worst, worstShare = nil, -1
    for _, part in ipairs(group.parts) do
        local share = RMS_TyreWear.getReplacementShare(vehicle, part)
        if share > worstShare or share == worstShare and part.wear > worst.wear then
            worst, worstShare = part, share
        end
    end
    return { name = RMS_TyreWorkshop.getName(group.name), position = group.position, isTrack = group.isTrack,
        status = getStatus(vehicle, worst), isDue = worstShare >= 1, replacementShare = worstShare }
end

---Reads the groups a player sees, the tyres a steel track covers only once due
-- @param table vehicle vehicle
-- @return table readings readings from front to rear, empty on a vehicle without tyre wear
function RMS_TyreWorkshop.readGroups(vehicle)
    local readings = {}
    if not RMS_TyreWear.getIsFollowed(vehicle) then
        return readings
    end
    for _, group in ipairs(vehicle.spec_rmsTyreWear.groups) do
        local reading = RMS_TyreWorkshop.readGroup(vehicle, group)
        if reading.isDue or not group.parts[1].isCovered then
            table.insert(readings, reading)
        end
    end
    return readings
end

---Tells whether an order covers a group
-- @param table vehicle vehicle
-- @param table group group of RMS_TyreWear
-- @param string? choice choice of getChoices
-- @return boolean isOrdered true when its tyres or tracks are replaced
function RMS_TyreWorkshop.getIsOrdered(vehicle, group, choice)
    local position = RMS_TyreWorkshop.getPosition(choice)
    if position ~= nil and group.position ~= position then
        return false
    end
    -- a tyre under a steel track stays as long as it is good
    return not group.parts[1].isCovered or RMS_TyreWorkshop.readGroup(vehicle, group).isDue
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

---Returns the axles that call new tyres or tracks, the most worn one without any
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

---Returns what new tyres or tracks of a group cost
-- @param table group group of RMS_TyreWear
-- @return float price price of the tyres or tracks, fitting left out
-- @return float labourHours hours of work
-- @return float hours hours the work lasts
local function getGroupCost(group)
    local C = RMS_Config.TYRES
    local price, labourHours, hours = 0, 0, 0
    for _, part in ipairs(group.parts) do
        if part.isTrack then
            price = price + (part.kind == "RUBBER_TRACK" and C.RUBBER_TRACK_PRICE * part.wheels[1].wheel.physics.width / C.RUBBER_TRACK_WIDTH
                or C.STEEL_TRACK_PRICE * part.beltCount)
            labourHours = labourHours + C.TRACK_LABOUR * part.beltCount
            hours = hours + C.TRACK_LABOUR * part.beltCount / C.TRACK_FITTERS
        end
        for _, tyre in ipairs(part.tyres) do
            if not tyre.isCopy then
                local size = tyre.visualWheel.radius ^ 2 * tyre.visualWheel.width
                local fitting = C.LABOUR.scale * size ^ C.LABOUR.exponent
                price = price + C.PRICE.scale * size ^ C.PRICE.exponent
                labourHours, hours = labourHours + fitting, hours + fitting
            end
        end
    end
    return price, labourHours, hours
end

---Returns the hours an order keeps the vehicle
-- @param table vehicle vehicle
-- @param string? choice choice of getChoices
-- @return float hours hours
function RMS_TyreWorkshop.getWorkHours(vehicle, choice)
    local total = 0
    for _, group in ipairs(vehicle.spec_rmsTyreWear.groups) do
        if RMS_TyreWorkshop.getIsOrdered(vehicle, group, choice) then
            local _, _, hours = getGroupCost(group)
            total = total + hours
        end
    end
    return total
end

---Returns the price of an order, group by group
-- @param table vehicle vehicle
-- @param string? choice choice of getChoices
-- @param string workshopKind workshop
-- @return table lines group, parts, labour, hours and price of each line
function RMS_TyreWorkshop.getPriceLines(vehicle, choice, workshopKind)
    local lines = {}
    for _, group in ipairs(vehicle.spec_rmsTyreWear.groups) do
        if RMS_TyreWorkshop.getIsOrdered(vehicle, group, choice) then
            local price, labourHours = getGroupCost(group)
            local parts = RealisticMechanicalSystems.getBilledPrice(price)
            local labour = RealisticMechanicalSystems.getLabourPrice(labourHours, workshopKind)
            table.insert(lines, { group = group.name, parts = parts, labour = labour, hours = labourHours, price = parts + labour })
        end
    end
    return lines
end

---Returns the lines of a group in a quote
-- @param table line line of getPriceLines, or the one a bill keeps of it
-- @return table quoteGroup label, price and lines
function RMS_TyreWorkshop.getQuoteGroup(line)
    return { label = RMS_TyreWorkshop.getName(line.group or line.key), price = line.price, lines = {
        { kind = "sub", label = g_i18n:getText("rms_tyre_quote_parts"), price = line.parts },
        { kind = "sub", label = RMS_FluidWorkshop.formatLabour(line.hours), price = line.labour } } }
end

---Returns the price of an order
-- @param table vehicle vehicle
-- @param string? choice choice of getChoices
-- @param string workshopKind workshop
-- @return float price price, call-out left out
function RMS_TyreWorkshop.getPrice(vehicle, choice, workshopKind)
    local total = 0
    for _, line in ipairs(RMS_TyreWorkshop.getPriceLines(vehicle, choice, workshopKind)) do
        total = total + line.price
    end
    return total
end

---Fits the new tyres or tracks of an order, on the server
-- @param table vehicle vehicle
-- @param string? choice choice of getChoices
function RMS_TyreWorkshop.fit(vehicle, choice)
    for _, group in ipairs(vehicle.spec_rmsTyreWear.groups) do
        if RMS_TyreWorkshop.getIsOrdered(vehicle, group, choice) then
            for _, part in ipairs(group.parts) do
                RMS_TyreWear.renew(vehicle, part)
            end
        end
    end
    RMS_TyreWear.share(vehicle)
    g_messageCenter:publish(MessageType.RMS_VEHICLE_RESALE_CHANGED, vehicle)
end

---Returns the price of the tyres and tracks worn beyond those of an average vehicle of the same hours
-- @param table vehicle vehicle
-- @return float price price, 0 on a vehicle without tyre wear
function RMS_TyreWorkshop.getResaleDeduction(vehicle)
    local deduction = 0
    if not RMS_TyreWear.getIsFollowed(vehicle) then
        return deduction
    end
    for _, group in ipairs(vehicle.spec_rmsTyreWear.groups) do
        local wear, usualWear = 0, 0
        for _, part in ipairs(group.parts) do
            wear = wear + math.min(RMS_TyreWear.getReplacementShare(vehicle, part), 1) / #group.parts
            usualWear = usualWear + RMS_TyreWear.getUsualWear(vehicle, part) / #group.parts
        end
        if wear > usualWear then
            local price, labourHours = getGroupCost(group)
            deduction = deduction + (wear - usualWear) * (RealisticMechanicalSystems.getBilledPrice(price)
                + RealisticMechanicalSystems.getLabourPrice(labourHours, RealisticMechanicalSystems.WORKSHOP.DEALER))
        end
    end
    return deduction
end

---Returns what the return of a leased vehicle bills for its tyres and tracks, from half their tread gone
-- @param table vehicle vehicle
-- @return float price price, 0 on a vehicle without tyre wear
function RMS_TyreWorkshop.getLeaseCharge(vehicle)
    local charge = 0
    if not RMS_TyreWear.getIsFollowed(vehicle) then
        return charge
    end
    local freeShare = RMS_Config.TYRES.LEASE_FREE_SHARE
    for _, group in ipairs(vehicle.spec_rmsTyreWear.groups) do
        local share = 0
        for _, part in ipairs(group.parts) do
            share = share + math.clamp((RMS_TyreWear.getTreadLost(part) - freeShare) / math.max(1 - part.wornShare - freeShare, 0.01), 0, 1)
                / #group.parts
        end
        if share > 0 then
            local price, labourHours = getGroupCost(group)
            charge = charge + share * (RealisticMechanicalSystems.getBilledPrice(price)
                + RealisticMechanicalSystems.getLabourPrice(labourHours, RealisticMechanicalSystems.WORKSHOP.DEALER))
        end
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
-- @return float price price, call-out included
function RMS_TyreWorkshop.getRefitPrice(vehicle, choice, workshopKind)
    return RMS_TyreWorkshop.getPrice(vehicle, choice, workshopKind) + RealisticMechanicalSystems.getCallOutPrice(workshopKind)
end

---Refits a trailer or an implement at once and bills its farm, on the server
-- @param table vehicle trailer or implement
-- @param string choice choice of getChoices
-- @param string workshopKind workshop
function RMS_TyreWorkshop.refit(vehicle, choice, workshopKind)
    local farmId = vehicle:getOwnerFarmId()
    local price = RMS_TyreWorkshop.getRefitPrice(vehicle, choice, workshopKind)
    if not getIsRefittedByGame(vehicle) or g_currentMission:getMoney(farmId) < price then
        return
    end
    g_currentMission:addMoney(-price, farmId, MoneyType.VEHICLE_REPAIR, true, true)
    RMS_TyreWorkshop.fit(vehicle, choice)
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
