-- Copyright © 2026 Squallqt. All rights reserved.

---Plug kit closing the hole of a tyre without taking its wheel off
RMS_PlugKit = {}

local modName = g_currentModName
local specName = "spec_" .. modName .. ".rmsPlugKit"
local modDirectory = g_currentModDirectory

local WARNING_DURATION = 2200 -- ms
local COUNT_BITS = 4
local MS_PER_SECOND = 1000

source(modDirectory .. "events/RMS_PlugKitEvent.lua")

---Shows a warning to the local player
-- @param string textKey l10n key of the warning
local function warn(textKey)
    g_currentMission:showBlinkingWarning(g_i18n:getText(textKey), WARNING_DURATION)
end

---Returns why the kit does nothing on a tyre
-- @param table kit plug kit
-- @param table vehicle vehicle
-- @param table part tyre part of RMS_TyreWear
-- @param table tyre tyre of the part
-- @return string? refusal l10n key of the reason, nil for a hole it may close
local function getRefusal(kit, vehicle, part, tyre)
    if RMS_TyreAir.getIsLost(vehicle, part, tyre) then
        return "rms_plugkit_lost"
    elseif tyre.leak == nil then
        return "rms_plugkit_no_hole"
    end
    return kit[specName].plugs == 0 and "rms_plugkit_empty" or nil
end

---Leaves the hole of a tyre as it is
-- @param table spec kit specialization
local function letGo(spec)
    if spec.tyre ~= nil then
        spec.vehicle, spec.part, spec.tyre, spec.heldTime = nil, nil, nil, 0
        RMS_Hud.showInspectionProgress(nil)
    end
end

---
function RMS_PlugKit.prerequisitesPresent(specializations)
    return true
end

---
function RMS_PlugKit.registerSavegameXMLPaths(schema, basePath)
    schema:register(XMLValueType.INT, basePath .. "." .. modName .. ".rmsPlugKit#plugs", "Plugs left in the kit")
end

---
function RMS_PlugKit.registerFunctions(handToolType)
    for _, name in ipairs({ "setRMSPlugs", "getRMSTyreAtWork", "writeRMSTyreWork" }) do
        SpecializationUtil.registerFunction(handToolType, name, RMS_PlugKit[name])
    end
end

---
function RMS_PlugKit.registerEventListeners(handToolType)
    for _, name in ipairs({ "onLoad", "onPostLoad", "onUpdate", "onWriteStream", "onReadStream", "onHeldStart", "onHeldEnd",
        "onRegisterActionEvents" }) do
        SpecializationUtil.registerEventListener(handToolType, name, RMS_PlugKit)
    end
end

---
function RMS_PlugKit:onLoad(xmlFile, baseDirectory)
    local spec = self[specName]
    spec.plugs, spec.heldTime = RMS_Config.TYRES.PLUGS.COUNT, 0
    spec.plugNode = I3DUtil.indexToObject(self.components, "plug", self.i3dMappings)
end

---
function RMS_PlugKit:onPostLoad(savegame)
    if savegame ~= nil then
        self:setRMSPlugs(savegame.xmlFile:getValue(savegame.key .. "." .. modName .. ".rmsPlugKit#plugs", 0))
    end
end

---
function RMS_PlugKit:saveToXMLFile(xmlFile, key, usedModNames)
    xmlFile:setValue(key .. "#plugs", self[specName].plugs)
end

---
function RMS_PlugKit:onWriteStream(streamId, connection)
    streamWriteUIntN(streamId, self[specName].plugs, COUNT_BITS)
end

---
function RMS_PlugKit:onReadStream(streamId, connection)
    self:setRMSPlugs(streamReadUIntN(streamId, COUNT_BITS))
end

---Keeps the plugs left in the kit, one of them on its needle
-- @param integer plugs plugs left
function RMS_PlugKit:setRMSPlugs(plugs)
    local spec = self[specName]
    spec.plugs = plugs
    setVisibility(spec.plugNode, plugs > 0)
end

---Closes the hole of a tyre with a plug of the kit a player carries, on the server
-- @param table kit plug kit
-- @param table player player asking
-- @param table vehicle vehicle
-- @param string partKey key of the tyre part in RMS_TyreWear
-- @param integer tyreIndex tyre of the part
function RMS_PlugKit.plug(kit, player, vehicle, partKey, tyreIndex)
    local part = vehicle.spec_rmsTyreWear.partsByKey[partKey]
    local tyre = part.tyres[tyreIndex]
    if kit:getCarryingPlayer() ~= player or getRefusal(kit, vehicle, part, tyre) ~= nil then
        return
    end
    RMS_TyreAir.closeHole(vehicle, part, tyre, true)
    RMS_TyreWear.share(vehicle)
    kit:setRMSPlugs(kit[specName].plugs - 1)
    RMS_PlugKitEvent.broadcastPlugs(kit, kit[specName].plugs)
end

---Returns the tyre a plug goes in, that stays the one shown wherever the player looks
-- @return table? vehicle vehicle, nil while the kit does nothing
-- @return table? part tyre part of RMS_TyreWear
-- @return table? tyre tyre of the part
function RMS_PlugKit:getRMSTyreAtWork()
    local spec = self[specName]
    return spec.vehicle, spec.part, spec.tyre
end

---Writes on the card of a tyre what the kit does to it
-- @param table reading reading of RMS_TyreWorkshop.readPart
function RMS_PlugKit:writeRMSTyreWork(reading)
    local spec = self[specName]
    reading.workState = spec.tyre ~= nil and g_i18n:getText("rms_plugkit_working") or nil
    reading.workDetail = string.format(g_i18n:getText("rms_plugkit_left"), spec.plugs)
end

---
function RMS_PlugKit:onUpdate(dt)
    local spec, player = self[specName], RMS_Utils.getLocalCarrier(self)
    if player == nil or not self:getIsHeld() then
        return
    end
    if spec.actionEventId ~= nil then
        local _, _, tyre = RMS_TyreAim.getTyre()
        g_inputBinding:setActionEventActive(spec.actionEventId, tyre ~= nil)
    end
    if spec.tyre == nil then
        return
    end
    local reach = RMS_TyreAim.REACH + spec.tyre.visualWheel.radius
    if spec.vehicle.isDeleted or calcDistanceFrom(spec.tyre.visualPart.node, player.rootNode) > reach then
        letGo(spec)
        return
    end
    spec.heldTime = spec.heldTime + dt / MS_PER_SECOND
    local share = math.min(spec.heldTime / RMS_Config.TYRES.PLUGS.SECONDS, 1)
    RMS_Hud.showInspectionProgress(share, "rms_plugkit_working")
    if share == 1 then
        RMS_PlugKitEvent.sendRequest(self, spec.vehicle, spec.part.key, table.find(spec.part.tyres, spec.tyre))
        letGo(spec)
    end
end

---
function RMS_PlugKit:onRegisterActionEvents()
    if not self:getIsActiveForInput(true) then
        return
    end

    local _, eventId = self:addActionEvent(InputAction.ACTIVATE_HANDTOOL, self, RMS_PlugKit.onAction, true, true, false, false, nil)
    g_inputBinding:setActionEventTextPriority(eventId, GS_PRIO_VERY_HIGH)
    g_inputBinding:setActionEventText(eventId, g_i18n:getText("rms_plugkit_action"))
    self[specName].actionEventId = eventId
end

---
function RMS_PlugKit:onAction(actionName, inputValue)
    local spec = self[specName]
    if inputValue == 0 then
        letGo(spec)
        return
    end
    local vehicle, part, tyre = RMS_TyreAim.getTyre()
    if tyre == nil or spec.tyre ~= nil then
        return
    end
    local refusal = getRefusal(self, vehicle, part, tyre)
    if refusal ~= nil then
        warn(refusal)
    else
        spec.vehicle, spec.part, spec.tyre = vehicle, part, tyre
    end
end

---
function RMS_PlugKit:onHeldStart()
    if RMS_Utils.getLocalCarrier(self) ~= nil then
        RMS_HeldKeys.set(InputAction.ACTIVATE_HANDTOOL, true)
    end
end

---
function RMS_PlugKit:onHeldEnd()
    if RMS_Utils.getLocalCarrier(self) ~= nil then
        RMS_HeldKeys.set(InputAction.ACTIVATE_HANDTOOL, false)
        letGo(self[specName])
    end
end
