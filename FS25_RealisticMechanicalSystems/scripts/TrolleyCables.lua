-- Copyright © 2026 Squallqt. All rights reserved.

---Cables of the trolley plugged into a machine, shown on each client: both leads of the charger and the cable of the diagnostic PC
RMS_TrolleyCables = {}

local SIDE_INTERVAL = 100 -- ms

local shown = {} -- by trolley

---Returns the cables shown for a trolley
-- @param table trolley trolley
-- @return table cables hoses, nodes and machine of each kind
local function getCables(trolley)
    if shown[trolley] == nil then
        shown[trolley] = { leads = {}, entries = {} }
    end
    return shown[trolley]
end

---Returns a node of a trolley by its mapping
-- @param table trolley trolley
-- @param string name i3d mapping
-- @return entityId node node
local function getNode(trolley, name)
    return trolley.i3dMappings[name].nodeId
end

---Shows or hides the leads of the charger hung on the trolley
-- @param table trolley trolley
-- @param boolean isStored true for them to hang there
local function showStoredLeads(trolley, isStored)
    for _, name in ipairs({ "storedLeads", "storedLeadsLod1" }) do
        setVisibility(getNode(trolley, name), isStored)
    end
end

---Shows both leads of the charger from the trolley to under a machine by its battery, their clamps out of sight in there, or hung on the trolley
-- @param table trolley trolley
-- @param table? target machine charged, nil for none
function RMS_TrolleyCables.showCharger(trolley, target)
    local cables = getCables(trolley)
    if cables.chargedMachine == target then
        return
    end
    cables.chargedMachine = target
    showStoredLeads(trolley, target == nil)
    for _, hose in ipairs(cables.leads) do
        hose:disconnect()
    end
    RMS_Utils.deleteNodes(cables.entries)
    if target == nil then
        return
    end

    local posts = RMS_BatteryPosts.get(target)
    for index, outlet in ipairs(RMS_BatteryCharger.OUTLETS) do
        cables.entries[index] = RMS_BatteryPosts.createNode(posts.places[index], posts.side)
        cables.leads[index] = cables.leads[index] or RMS_Hose.new(RMS_Hose.KINDS.CHARGER)
        cables.leads[index]:connect({ node = getNode(trolley, outlet) }, { node = cables.entries[index], machine = target })
    end
end

---Shows the cable of the PC from its box to under the cab of a machine, by the side the trolley is on, or coiled on the trolley
-- @param table trolley trolley with the PC
-- @param table? target machine the PC is plugged into, nil for none
function RMS_TrolleyCables.showDiagnostic(trolley, target)
    local cables, place, side = getCables(trolley), nil, nil
    if cables.diagnosedMachine == target and (target == nil or g_time < cables.sideTime) then
        return
    end
    cables.diagnosedMachine, cables.sideTime = target, g_time + SIDE_INTERVAL
    if target ~= nil then
        local length
        length, place, side = RMS_DiagnosticTool.getCableLength(trolley, target, cables.sill)
        if length > RMS_Hose.KINDS.DIAGNOSTIC.length then
            place, side = select(2, RMS_DiagnosticTool.getCableLength(trolley, target))
        end
    end
    if cables.sill == place then
        return
    end
    cables.sill = place
    setVisibility(getNode(trolley, "diagnosticCoil"), place == nil)
    if cables.diagnostic ~= nil then
        cables.diagnostic:disconnect()
    end
    RMS_Utils.deleteNodes({ cables.sillNode })
    cables.sillNode = nil
    if place ~= nil then
        cables.sillNode = RMS_BatteryPosts.createNode(place, side)
        cables.diagnostic = cables.diagnostic or RMS_Hose.new(RMS_Hose.KINDS.DIAGNOSTIC)
        cables.diagnostic:connect({ node = getNode(trolley, "diagnosticOutlet") }, { node = cables.sillNode, machine = target })
    end
end

---Deletes the cables of a trolley
-- @param table trolley trolley
function RMS_TrolleyCables.delete(trolley)
    local cables = shown[trolley]
    if cables == nil then
        return
    end
    for _, hose in ipairs(cables.leads) do
        hose:delete()
    end
    if cables.diagnostic ~= nil then
        cables.diagnostic:delete()
    end
    RMS_Utils.deleteNodes(cables.entries)
    RMS_Utils.deleteNodes({ cables.sillNode })
    shown[trolley] = nil
end
