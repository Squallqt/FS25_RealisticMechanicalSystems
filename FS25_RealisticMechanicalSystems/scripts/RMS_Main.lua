-- Copyright © 2026 Squallqt. All rights reserved.

---Mission integration of the mod: game hooks, map events and the simulation round
RMS_Main = {}

RMS_SoundManager = {}

---Plays a sample once
-- @param table? sample sample
-- @param table? afterSample sample whose end starts this one
function RMS_SoundManager.playSample(sample, afterSample)
    g_soundManager:playSample(sample, 0, afterSample)
end

---Plays a sample once from the place of a node, from its start again when it plays already
-- @param table? sample sample loaded under the root of the world, a hidden node keeping it silent
-- @param entityId node node, the last place kept once it is deleted
function RMS_SoundManager.playSampleAt(sample, node)
    -- a dedicated server has no sound node
    if sample == nil or sample.soundNode == nil then
        return
    end
    if entityExists(node) then
        setWorldTranslation(sample.soundNode, getWorldTranslation(node))
    end
    RMS_SoundManager.stopSample(sample, 0, 0)
    RMS_SoundManager.playSample(sample)
end

---Stops a sample, its delay and fade out in ms
-- @param table? sample sample
-- @param float? delay delay (ms)
-- @param float? fadeOut fade out (ms)
function RMS_SoundManager.stopSample(sample, delay, fadeOut)
    g_soundManager:stopSample(sample, delay, fadeOut)
end

---Tells whether a sample is playing
-- @param table? sample sample
-- @return boolean isPlaying true while it plays
function RMS_SoundManager.getIsSamplePlaying(sample)
    return g_soundManager:getIsSamplePlaying(sample)
end

---Starts or stops a looping sample, its stop delay and fade out in ms
-- @param table? sample sample
-- @param boolean shouldPlay true to play it
-- @param float? delay stop delay (ms)
-- @param float? fadeOut fade out (ms)
function RMS_SoundManager.setSamplePlaying(sample, shouldPlay, delay, fadeOut)
    local isPlaying = RMS_SoundManager.getIsSamplePlaying(sample)
    if shouldPlay and not isPlaying then
        RMS_SoundManager.playSample(sample)
    elseif not shouldPlay and isPlaying then
        RMS_SoundManager.stopSample(sample, delay, fadeOut)
    end
end

---Sets the pitch offset of a sample
-- @param table? sample sample
-- @param float pitchShift pitch offset
function RMS_SoundManager.setSamplePitchOffset(sample, pitchShift)
    g_soundManager:setSamplePitchOffset(sample, pitchShift)
end

---Plays a sample from a point of its recording
-- @param table sample sample
-- @param float offset point of the recording in ms
function RMS_SoundManager.playSampleFrom(sample, offset)
    if sample.isEmptySample or sample.soundSample == nil then
        return
    end
    local volume = g_soundManager:getModifierFactor(sample, "volume") * g_soundManager:getCurrentSampleVolume(sample)
    playSample(sample.soundSample, sample.loops, volume, offset, 0, 0)
end

---Returns the length of the start recording of an engine sound
-- @param table sample sample
-- @return float duration duration in ms, 0 for a sound without one
function RMS_SoundManager.getSampleStartDuration(sample)
    return g_soundManager:getSampleLoopSynthesisStartDuration(sample)
end

---Returns the volume of a sample before its offset
-- @param table sample sample
-- @return float volume volume
function RMS_SoundManager.getSampleVolume(sample)
    return sample.current.volume * g_soundManager:getCurrentFadeFactor(sample) * sample.volumeScale
end

---Sets the volume offset of a sample
-- @param table? sample sample
-- @param float volumeOffset volume offset
function RMS_SoundManager.setSampleVolumeOffset(sample, volumeOffset)
    g_soundManager:setSampleVolumeOffset(sample, volumeOffset)
end

local modDirectory, modName = g_currentModDirectory, g_currentModName

RMS_Main.BREAKDOWN_TEXTS = {
    br = "translations/breakdowns/l10n_br.xml",
    cs = "translations/breakdowns/l10n_cs.xml",
    ct = "translations/breakdowns/l10n_ct.xml",
    cz = "translations/breakdowns/l10n_cz.xml",
    da = "translations/breakdowns/l10n_da.xml",
    de = "translations/breakdowns/l10n_de.xml",
    ea = "translations/breakdowns/l10n_ea.xml",
    en = "translations/breakdowns/l10n_en.xml",
    es = "translations/breakdowns/l10n_es.xml",
    fc = "translations/breakdowns/l10n_fc.xml",
    fi = "translations/breakdowns/l10n_fi.xml",
    fr = "translations/breakdowns/l10n_fr.xml",
    hu = "translations/breakdowns/l10n_hu.xml",
    id = "translations/breakdowns/l10n_id.xml",
    it = "translations/breakdowns/l10n_it.xml",
    jp = "translations/breakdowns/l10n_jp.xml",
    kr = "translations/breakdowns/l10n_kr.xml",
    nl = "translations/breakdowns/l10n_nl.xml",
    no = "translations/breakdowns/l10n_no.xml",
    pl = "translations/breakdowns/l10n_pl.xml",
    pt = "translations/breakdowns/l10n_pt.xml",
    ro = "translations/breakdowns/l10n_ro.xml",
    ru = "translations/breakdowns/l10n_ru.xml",
    sv = "translations/breakdowns/l10n_sv.xml",
    tr = "translations/breakdowns/l10n_tr.xml",
    uk = "translations/breakdowns/l10n_uk.xml",
    vi = "translations/breakdowns/l10n_vi.xml"
}

---Adds the breakdown texts of the game language
function RMS_Main.loadBreakdownTexts()
    local filename = RMS_Main.BREAKDOWN_TEXTS[g_languageShort]
    local xmlFile = XMLFile.load("rmsBreakdownTexts", modDirectory .. filename)
    xmlFile:iterate("l10n.texts.text", function(_, key)
        g_i18n:setText(xmlFile:getString(key .. "#name"), xmlFile:getString(key .. "#text"))
    end)
    xmlFile:delete()
end

RMS_Main.loadBreakdownTexts()

---Adds the store categories of modDesc, read by the game for DLCs only
function RMS_Main.loadStoreCategories()
    local xmlFile = XMLFile.load("rmsModDesc", modDirectory .. "modDesc.xml")
    xmlFile:iterate("modDesc.storeCategories.storeCategory", function(_, key)
        g_storeManager:loadCategoryFromXML(xmlFile, key, modDirectory, modName, true)
    end)
    xmlFile:delete()
end

RMS_Main.loadStoreCategories()

source(g_currentModDirectory .. "scripts/RMS_Config.lua")
source(g_currentModDirectory .. "scripts/RMS_Utils.lua")
source(g_currentModDirectory .. "scripts/RMS_Fluids.lua")
source(g_currentModDirectory .. "scripts/RMS_FluidTransfer.lua")
source(g_currentModDirectory .. "scripts/RMS_FluidStorage.lua")
source(g_currentModDirectory .. "scripts/RMS_Bodywork.lua")
source(g_currentModDirectory .. "scripts/RMS_EngineRemap.lua")
source(g_currentModDirectory .. "scripts/RMS_FluidWorkshop.lua")
source(g_currentModDirectory .. "scripts/RMS_ProgressRing.lua")
source(g_currentModDirectory .. "scripts/RMS_ProductionYearData.lua")
source(g_currentModDirectory .. "scripts/RMS_ProductionYear.lua")
source(g_currentModDirectory .. "scripts/RMS_TyreTreadData.lua")
source(g_currentModDirectory .. "scripts/RMS_TyreLoadData.lua")
source(g_currentModDirectory .. "scripts/RMS_TyrePressure.lua")
source(g_currentModDirectory .. "scripts/core/RMS_TyreAir.lua")
source(g_currentModDirectory .. "scripts/RMS_TyreLabel.lua")
source(g_currentModDirectory .. "scripts/RMS_TyreLook.lua")
source(g_currentModDirectory .. "scripts/RMS_TyreWorkshop.lua")
source(g_currentModDirectory .. "scripts/RMS_TyrePanel.lua")
source(g_currentModDirectory .. "scripts/RMS_TyreAim.lua")
source(g_currentModDirectory .. "scripts/RMS_Hose.lua")
source(g_currentModDirectory .. "scripts/RMS_HoseWay.lua")
source(g_currentModDirectory .. "scripts/RMS_BatteryPosts.lua")
source(g_currentModDirectory .. "scripts/RMS_TrolleyCables.lua")
source(g_currentModDirectory .. "scripts/RMS_AirLine.lua")
source(g_currentModDirectory .. "scripts/objects/RMS_BatteryChargerAimData.lua")
source(g_currentModDirectory .. "scripts/objects/RMS_FaultMemory.lua")
source(g_currentModDirectory .. "scripts/RMS_DebugReading.lua")
source(g_currentModDirectory .. "scripts/RMS_DebugCanvas.lua")
source(g_currentModDirectory .. "scripts/RMS_DebugZones.lua")
source(g_currentModDirectory .. "scripts/RMS_DebugWindow.lua")
source(g_currentModDirectory .. "scripts/RMS_Leasing.lua")
source(g_currentModDirectory .. "scripts/RMS_Welcome.lua")
source(g_currentModDirectory .. "scripts/RMS_HudLayout.lua")
source(g_currentModDirectory .. "scripts/RMS_Hud.lua")
source(g_currentModDirectory .. "scripts/RMS_Api.lua")
source(g_currentModDirectory .. "scripts/RMS_HeldKeys.lua")
source(g_currentModDirectory .. "scripts/RMS_ToolCheckSound.lua")
source(g_currentModDirectory .. "scripts/RMS_HitchAim.lua")
source(g_currentModDirectory .. "scripts/RMS_HitchHand.lua")
source(g_currentModDirectory .. "scripts/RMS_HitchLink.lua")
source(g_currentModDirectory .. "scripts/RMS_OnFootKeys.lua")
source(g_currentModDirectory .. "events/RMS_WorkshopStatusEvent.lua")
source(g_currentModDirectory .. "events/RMS_ServiceRequestEvent.lua")
source(g_currentModDirectory .. "events/RMS_TyreFitEvent.lua")
source(g_currentModDirectory .. "events/RMS_RepairPickEvent.lua")
source(g_currentModDirectory .. "events/RMS_BodyworkColorEvent.lua")
source(g_currentModDirectory .. "events/RMS_ServiceResultEvent.lua")
source(g_currentModDirectory .. "events/RMS_FluidTransferRequestEvent.lua")
source(g_currentModDirectory .. "events/RMS_BatteryChargerRequestEvent.lua")
source(g_currentModDirectory .. "events/RMS_DiagnosticRequestEvent.lua")
source(g_currentModDirectory .. "events/RMS_CancelServiceEvent.lua")
source(g_currentModDirectory .. "events/RMS_SettingsSyncEvent.lua")
source(g_currentModDirectory .. "events/RMS_WelcomeEvent.lua")
source(g_currentModDirectory .. "events/RMS_EffectSyncEvent.lua")
source(g_currentModDirectory .. "events/RMS_LogEntrySyncEvent.lua")
source(g_currentModDirectory .. "events/RMS_ConsoleCommandEvent.lua")
source(g_currentModDirectory .. "events/RMS_TrackingChoiceEvent.lua")
source(g_currentModDirectory .. "events/RMS_StartEvent.lua")
source(g_currentModDirectory .. "events/RMS_FieldInspectionEvent.lua")
source(g_currentModDirectory .. "events/RMS_BatteryIsolatorEvent.lua")
source(g_currentModDirectory .. "events/RMS_AirBlowerEvent.lua")
source(g_currentModDirectory .. "events/RMS_TowBarEvent.lua")
source(g_currentModDirectory .. "events/RMS_CableClampEvent.lua")
source(g_currentModDirectory .. "events/RMS_DrivetrainEvent.lua")
source(g_currentModDirectory .. "events/RMS_TripResetEvent.lua")
source(g_currentModDirectory .. "events/RMS_FanReversalEvent.lua")
source(g_currentModDirectory .. "events/RMS_DebugReadingEvent.lua")
source(g_currentModDirectory .. "events/RMS_HitchEvent.lua")
source(g_currentModDirectory .. "events/RMS_HitchHoseEvent.lua")
source(g_currentModDirectory .. "events/RMS_HitchHeightEvent.lua")
source(g_currentModDirectory .. "events/RMS_HitchLinkEvent.lua")
source(g_currentModDirectory .. "events/RMS_TrailerHoldEvent.lua")



-- class and file of each specialization of the mod, by its name in the vehicle types
local SPECIALIZATIONS = {
    rmsImplementGreasing = { "RMS_ImplementGreasing", "scripts/RMS_ImplementGreasing.lua" },
    rmsHarvestLoad = { "RMS_HarvestLoad", "scripts/RMS_HarvestLoad.lua" },
    rmsToolPower = { "RMS_ToolPower", "scripts/RMS_ToolPower.lua" },
    rmsTyreWear = { "RMS_TyreWear", "scripts/core/RMS_TyreWear.lua" },
    rmsHitch = { "RMS_Hitch", "scripts/RMS_Hitch.lua" },
    rmsTrailerHold = { "RMS_TrailerHold", "scripts/RMS_TrailerHold.lua" },
    RealisticMechanicalSystems = { "RealisticMechanicalSystems", "scripts/core/RMS_Specialization.lua" }
}

---Declares the specializations of the mod, the vehicle types taking theirs once the game has them all
local function declareSpecializations()
    for _, name in ipairs({ "RealisticMechanicalSystems", "rmsImplementGreasing", "rmsHarvestLoad", "rmsToolPower",
        "rmsTyreWear", "rmsHitch", "rmsTrailerHold" }) do
        local className, filename = unpack(SPECIALIZATIONS[name])
        g_specializationManager:addSpecialization(name, className, modDirectory .. filename, "")
    end
    TypeManager.finalizeTypes = Utils.appendedFunction(TypeManager.finalizeTypes, RMS_Main.addSpecializationsToTypes)
end

local RMS_REQUIRED_SPECIALIZATIONS = {"motorized", "wheels", "enterable"}

local RMS_REJECTED_SPECIALIZATIONS = {"pushHandTool", "locomotive", "motorbike"}

---Tells whether a vehicle type is a machine RMS manages
-- @param table vehicleType vehicle type
-- @return boolean isManaged true for such a machine
local function getIsTypeManagedByRMS(vehicleType)
	local specializations = vehicleType.specializationsByName
	if specializations.RealisticMechanicalSystems ~= nil then
		return false
	end

	for _, name in ipairs(RMS_REQUIRED_SPECIALIZATIONS) do
		if specializations[name] == nil then
			return false
		end
	end

	for _, name in ipairs(RMS_REJECTED_SPECIALIZATIONS) do
		if specializations[name] ~= nil then
			return false
		end
	end

	return true
end

---Tells whether RMS wears the tyres and tracks of a vehicle type
-- @param table specializations specializations of the type, by name
-- @return boolean isWearing true with wheels on the ground, a train, a motorbike or a machine pushed by hand not
local function getHasTyreWear(specializations)
	for _, name in ipairs(RMS_REJECTED_SPECIALIZATIONS) do
		if specializations[name] ~= nil then
			return false
		end
	end
	return specializations.wheels ~= nil and specializations.splineVehicle == nil
end

---Tells whether a vehicle type takes the greasing or the tyre wear without being a machine RMS manages
-- @param table vehicleType vehicle type
-- @return boolean isImplement true for such a type
local function getIsImplementType(vehicleType)
	local specializations = vehicleType.specializationsByName
	return (specializations.attachable ~= nil and specializations.wearable ~= nil or getHasTyreWear(specializations))
		and specializations.RealisticMechanicalSystems == nil and specializations.rmsImplementGreasing == nil
end

---Tells whether a vehicle type is a harvester
-- @param table vehicleType vehicle type
-- @return boolean isHarvester true for a harvester
local function getIsHarvesterType(vehicleType)
	local specializations = vehicleType.specializationsByName
	return specializations.combine ~= nil and specializations.rmsHarvestLoad == nil
end

---Adds a specialization to a vehicle type
-- @param table vehicleType vehicle type
-- @param string specName name of the specialization
local function addSpecialization(vehicleType, specName)
	local addedSpecialization = g_specializationManager:getSpecializationObjectByName(specName)
	vehicleType.specializationsByName[specName] = addedSpecialization
	-- by hand: the function of the game puts the name of the mod before the one savegames and code read
	table.insert(vehicleType.specializationNames, specName)
	table.insert(vehicleType.specializations, addedSpecialization)
end

---Takes out of a vehicle type the names a mod added without their specialization
-- @param table vehicleType vehicle type
local function removeEmptyNames(vehicleType)
	local names = vehicleType.specializationNames
	for index = #names, 1, -1 do
		-- the game gives data to as many names as there are specializations, the last ones getting none
		if #names > #vehicleType.specializations and vehicleType.specializationsByName[names[index]] == nil then
			table.remove(names, index)
		end
	end
end

---
function RMS_Main.addSpecializationsToTypes()
	for _, vehicleType in pairs(g_vehicleTypeManager.types) do
		removeEmptyNames(vehicleType)
		if getIsTypeManagedByRMS(vehicleType) then
			addSpecialization(vehicleType, "RealisticMechanicalSystems")
		elseif getIsImplementType(vehicleType) then
			addSpecialization(vehicleType, "rmsImplementGreasing")
		end
		if getIsHarvesterType(vehicleType) then
			addSpecialization(vehicleType, "rmsHarvestLoad")
		end
		if vehicleType.specializationsByName.powerConsumer ~= nil and vehicleType.specializationsByName.rmsToolPower == nil then
			addSpecialization(vehicleType, "rmsToolPower")
		end
		if vehicleType.specializationsByName.rmsTyreWear == nil and getHasTyreWear(vehicleType.specializationsByName) then
			addSpecialization(vehicleType, "rmsTyreWear")
		end
		if vehicleType.specializationsByName.attachable ~= nil and vehicleType.specializationsByName.rmsHitch == nil then
			addSpecialization(vehicleType, "rmsHitch")
		end
		if vehicleType.specializationsByName.attachable ~= nil and getHasTyreWear(vehicleType.specializationsByName)
			and vehicleType.specializationsByName.rmsTrailerHold == nil then
			addSpecialization(vehicleType, "rmsTrailerHold")
		end
	end
end


---Declares the hand tools of the mod, specializations before types
function RMS_Main.loadHandToolTypes()
    local declarations = XMLFile.load("rmsToolTypes", modDirectory .. "xml/handTools.xml")
    declarations:iterate("handTools.specializations.specialization", function(_, path)
        g_handToolSpecializationManager:addSpecialization(declarations:getString(path .. "#name"),
            declarations:getString(path .. "#className"), modDirectory .. declarations:getString(path .. "#filename"))
    end)
    declarations:iterate("handTools.types.type", function(_, path)
        g_handToolTypeManager:loadTypeFromXML(declarations.handle, path, false, nil, modName)
    end)
    declarations:delete()
end

RMS_Main.loadHandToolTypes()


---
function RMS_Main:onStartMission()
    RMS_Gui.loadScreens()

    local hud = RMS_Hud:new()
    hud:setScale(g_gameSettings:getValue(GameSettings.SETTING.UI_SCALE))
    RMS_Main.hud = hud

    local gameHud = g_currentMission.hud
    table.insert(gameHud.displayComponents, hud)
    gameHud.setControlledVehicle = Utils.appendedFunction(gameHud.setControlledVehicle, function(_, vehicle)
        hud:setVehicle(vehicle)
        RMS_DebugWindow.follow(vehicle)
    end)
    gameHud.drawControlledEntityHUD = Utils.appendedFunction(gameHud.drawControlledEntityHUD, function()
        hud:draw()
    end)
    -- the meter and the fill levels stay over the debug window
    gameHud.drawControlledEntityHUD = Utils.prependedFunction(gameHud.drawControlledEntityHUD, function()
        if gameHud.isVisible then
            RMS_DebugWindow.draw(hud.vehicle)
        end
    end)

    local condition = g_storeManager:getSpecTypeByName("wearable")
    local getGameCondition = condition.getValueFunc
    condition.getValueFunc = function(storeItem, realItem, configurations, saleItem)
        return RMS_Main.getShopCondition(storeItem, realItem, saleItem)
            or getGameCondition(storeItem, realItem, configurations, saleItem)
    end

    RMS_Main:forceWorkshopUpdate()
    RMS_Main:onMinuteChanged()
end


---Follows the services and resale changes the workshop screen of the game shows
-- @param table screen workshop screen of the game
function RMS_Main.subscribeWorkshopMessages(screen)
    g_messageCenter:subscribe(MessageType.RMS_VEHICLE_RESALE_CHANGED, RMS_Main.onWorkshopResaleChanged, screen)
    g_messageCenter:subscribe(MessageType.RMS_VEHICLE_SERVICE_CHANGED, RMS_Main.onWorkshopServiceChanged, screen)
end

---Reloads the workshop list on a payment change
-- @param table screen workshop screen of the game
-- @param table vehicle vehicle whose payment changed
function RMS_Main.onWorkshopResaleChanged(screen, vehicle)
    if table.hasElement(screen.vehicles, vehicle) then
        screen.needsListReload = true
    end
end

---Refreshes the buttons of the machine shown when its service starts or ends
-- @param table screen workshop screen of the game
-- @param table vehicle vehicle whose service changed
function RMS_Main.onWorkshopServiceChanged(screen, vehicle)
    if screen.vehicle == vehicle then
        screen:setVehicle(vehicle)
    end
end

---
function RMS_Main.holdSaleDuringService(screenInstance, vehicle)
    if vehicle ~= nil and RMS_Leasing.getIsInService(vehicle) then
        screenInstance.canBeSold = false
        screenInstance.sellButton:setDisabled(true)
    end
end

---Returns the workshop a game workshop screen stands for
-- @param table screenInstance workshop screen of the game
-- @return string workshopKind RealisticMechanicalSystems.WORKSHOP
function RMS_Main.getWorkshopType(screenInstance)
    local WORKSHOP = RealisticMechanicalSystems.WORKSHOP
    if screenInstance.isMobileWorkshop then
        return WORKSHOP.MOBILE
    elseif screenInstance.isOwnWorkshop then
        return WORKSHOP.OWN
    end
    return WORKSHOP.DEALER
end

---Opens the workshop dialog in place of the game's repair
-- @param table screenInstance workshop screen of the game
function RMS_Main.onWorkshopButton(screenInstance)
    RMS_WorkshopWindow.show(screenInstance.vehicle, RMS_Main.getWorkshopType(screenInstance))
end

---
function RMS_Main.onScreenOpen(screen)
    if screen:isa(WorkshopScreen) then
        RMS_Main.workshopScreen = screen
        RMS_Main.subscribeWorkshopMessages(screen)
        RMS_TyreWorkshop.onScreenOpen(screen)
    end
end

---Tells whether the workshop screen of the game lists a vehicle
-- @param table vehicle vehicle
-- @return boolean isListed true while its list holds it
function RMS_Main.getIsWorkshopShowing(vehicle)
    local screen = RMS_Main.workshopScreen
    return screen ~= nil and table.hasElement(screen.vehicles, vehicle)
end

---
function RMS_Main.onScreenClose(screen)
    if screen:isa(WorkshopScreen) then
        RMS_Main.workshopScreen = nil
        g_messageCenter:unsubscribe(MessageType.RMS_VEHICLE_RESALE_CHANGED, screen)
        g_messageCenter:unsubscribe(MessageType.RMS_VEHICLE_SERVICE_CHANGED, screen)
        RMS_TyreWorkshop.onScreenClose(screen)
    end
end

---Redirects the game's repair button to the workshop dialog
-- @param table screenInstance workshop screen of the game
-- @param table? vehicle vehicle shown
function RMS_Main.addWorkshopButton(screenInstance, vehicle)
    local button = screenInstance.repairButton
    if screenInstance.rmsOriginalRepairCallback == nil then
        screenInstance.rmsOriginalRepairCallback = button.onClickCallback
    end
    local spec = vehicle ~= nil and vehicle.spec_RealisticMechanicalSystems or nil
    if spec == nil or spec.isUntracked or RealisticMechanicalSystems.isMissionVehicle(vehicle) then
        button.onClickCallback = screenInstance.rmsOriginalRepairCallback
        return
    end
    button.onClickCallback = function()
        RMS_Main.onWorkshopButton(screenInstance)
    end
    button:setDisabled(false)
end


---Redirects the game's repaint button to the paint order of the workshop dialog on a machine RMS manages
-- @param table screenInstance workshop screen of the game
-- @param table? vehicle vehicle shown
function RMS_Main.hookRepaintButton(screenInstance, vehicle)
    local button = screenInstance.repaintButton
    if screenInstance.rmsOriginalRepaintCallback == nil then
        screenInstance.rmsOriginalRepaintCallback = button.onClickCallback
    end
    local spec = vehicle ~= nil and vehicle.spec_RealisticMechanicalSystems or nil
    if spec == nil or spec.isUntracked or RealisticMechanicalSystems.isMissionVehicle(vehicle) then
        button.onClickCallback = screenInstance.rmsOriginalRepaintCallback
        return
    end
    button.onClickCallback = function()
        RMS_WorkshopWindow.show(screenInstance.vehicle, RMS_Main.getWorkshopType(screenInstance), RealisticMechanicalSystems.STATUS.BODYWORK)
    end
    button:setText(g_i18n:getText("button_repaint"))
    button:setDisabled(screenInstance.isMobileWorkshop)
end


---Stops the native repaint event on RMS vehicles
-- @param table event repaint event of the game
-- @param function superFunc original function
-- @param Connection connection connection the event comes from
-- @return any result what the game's function returns, on a vehicle RMS leaves alone
function RMS_Main.runNativeRepaintEvent(event, superFunc, connection)
    local vehicle = event.vehicle
    if vehicle ~= nil and vehicle.spec_RealisticMechanicalSystems ~= nil
        and not vehicle.spec_RealisticMechanicalSystems.isUntracked then
        return
    end
    return superFunc(event, connection)
end


---Writes the vehicle price missing from the native BuyVehicleData stream
-- @param table data purchase data
-- @param function superFunc original function
-- @param integer streamId stream id
-- @param Connection connection connection
function RMS_Main.writeBuyVehicleDataPrice(data, superFunc, streamId, connection)
    superFunc(data, streamId, connection)
    streamWriteInt32(streamId, math.floor(data.price))
end


---Reads the vehicle price missing from the native BuyVehicleData stream
-- @param table data purchase data
-- @param function superFunc original function
-- @param integer streamId stream id
-- @param Connection connection connection
function RMS_Main.readBuyVehicleDataPrice(data, superFunc, streamId, connection)
    superFunc(data, streamId, connection)
    data.price = streamReadInt32(streamId)
end


---Hides the colors a full repaint changes from an owned machine
-- @param table screen shop configurator
-- @param table storeItem store item
-- @param table? vehicle owned machine, nil in the shop
function RMS_Main.removeShopConfigPaintColors(screen, storeItem, vehicle)
    local spec = vehicle ~= nil and vehicle.spec_RealisticMechanicalSystems or nil
    if spec == nil or spec.isUntracked then
        return
    end
    local paintZones = {}
    for _, zone in ipairs(RMS_Bodywork.getColorZones(vehicle)) do
        paintZones[zone] = true
    end
    local colorPickers = {}
    for _, option in ipairs(screen.colorPickers) do
        if not paintZones[option.configName] then
            table.insert(colorPickers, option)
        end
    end
    screen.colorPickers = colorPickers
    screen.displayableColorCount = #colorPickers
end

---Keeps an owned machine's paint whatever the configurator picks
-- @param table screen shop configurator
-- @param table storeItem store item
-- @param table? vehicle owned machine, nil in the shop
function RMS_Main.keepShopConfigPaintColors(screen, storeItem, vehicle)
    local spec = vehicle ~= nil and vehicle.spec_RealisticMechanicalSystems or nil
    if spec == nil or spec.isUntracked then
        return
    end
    for _, zone in ipairs(RMS_Bodywork.getColorZones(vehicle)) do
        screen.configurations[zone] = vehicle.configurations[zone]
        local data = vehicle.configurationData[zone]
        screen.configurationData[zone] = data ~= nil and table.clone(data, math.huge) or nil
    end
end

---Prices a purchase's colors at the RMS paint instead of their options
-- @param table manager economy manager
-- @param function superFunc original function
-- @param table storeItem store item
-- @param table? configurations configurations of the purchase
-- @param table? saleItem used machine on sale
-- @return float price price
-- @return float upgradePrice price of the options
function RMS_Main.getBuyPaintPrice(manager, superFunc, storeItem, configurations, saleItem)
    local price, upgradePrice = superFunc(manager, storeItem, configurations, saleItem)
    if configurations ~= nil then
        local paintPrice, optionPrice = RMS_Bodywork.getPurchaseColorPrices(storeItem, configurations, saleItem)
        if paintPrice ~= nil then
            price = price - optionPrice + paintPrice
            upgradePrice = upgradePrice - optionPrice + paintPrice
        end
    end
    return price, upgradePrice
end

---Writes the paint on the first color row changed, 0 on the others
-- @param table screen shop configurator
-- @param function superFunc original function
-- @param string configName configuration
-- @param integer configIndex option of the configuration
-- @param table priceElement price text of the row
-- @param table? vehicle owned machine, nil in the shop
function RMS_Main.setShopConfigPaintPrice(screen, superFunc, configName, configIndex, priceElement, vehicle)
    superFunc(screen, configName, configIndex, priceElement, vehicle)
    if vehicle == nil and screen.storeItem.configurations[configName][configIndex]:isa(VehicleConfigurationItemColor) then
        local paintPrice, _, paintedZone = RMS_Bodywork.getPurchaseColorPrices(
            screen.storeItem, screen.configurations, screen.saleItem)
        if paintPrice ~= nil then
            priceElement:setText("+" .. g_i18n:formatMoney(paintedZone == configName and paintPrice or 0))
        end
    end
end

---Rewrites the price of every color row once a choice changes
-- @param table screen shop configurator
-- @param table storeItem store item
-- @param table? vehicle owned machine, nil in the shop
function RMS_Main.updateShopConfigPaintPrices(screen, storeItem, vehicle)
    if vehicle ~= nil or storeItem.configurations == nil then
        return
    end
    for index, option in ipairs(screen.colorPickers) do
        local colorElement = screen.colorElements[index]
        if colorElement ~= nil then
            screen:setConfigPrice(option.configName, screen.configurations[option.configName],
                colorElement.parent:getDescendantByName("price"), vehicle)
        end
    end
end

---Tells whether RMS tracks a store item
-- @param table xmlFile file of the store item
-- @param string? customEnvironment mod of the store item
-- @return boolean isTracked true when RMS tracks it
local function loadIsTracked(xmlFile, customEnvironment)
    return RealisticMechanicalSystems.getIsStoreItemTracked(xmlFile, customEnvironment)
end

---Tells whether the shop rates a tracked machine or store item
-- @param table storeItem store item
-- @param table? vehicle owned machine
-- @return boolean isRated true when the shop rates it
local function getIsRated(storeItem, vehicle)
    local isTracked = storeItem.specs.reliability == true
    if vehicle ~= nil then
        local spec = vehicle.spec_RealisticMechanicalSystems
        isTracked = spec ~= nil and not spec.isUntracked
    end
    return isTracked and storeItem.specs.power ~= nil
end

---Returns the launch year text of a rated item
-- @param table storeItem store item
-- @param table? vehicle owned machine
-- @return string? text launch year, nil for an item not rated
local function getLaunchYear(storeItem, vehicle)
    if getIsRated(storeItem, vehicle) then
        local year, source = RMS_ProductionYear.getYear(storeItem)
        if source == RMS_ProductionYear.SOURCE.UNKNOWN then
            return g_i18n:getText("rms_shop_launch_year_unknown")
        end
        return string.format(g_i18n:getText("rms_shop_launch_year"), year)
    end
end

---Returns the reliability text of a rated item
-- @param table storeItem store item
-- @param table? vehicle owned machine
-- @return string? text reliability, nil for an item not rated
local function getShopReliability(storeItem, vehicle)
    if getIsRated(storeItem, vehicle) then
        local reliability = RealisticMechanicalSystems.getMakeReliability(vehicle, storeItem)
        return RMS_Utils.describeReliability(reliability, true)
    end
end

---Returns the service access text of a rated item
-- @param table storeItem store item
-- @param table? vehicle owned machine
-- @param table? configurations configurations picked
-- @return string? text service access, nil for an item not rated
local function getServiceAccess(storeItem, vehicle, configurations)
    if getIsRated(storeItem, vehicle) then
        return RMS_Utils.formatServiceAccess(vehicle, storeItem, configurations, true)
    end
end

---Returns the condition the shop shows: last maintenance of a machine, owner care of an offer
-- @param table storeItem store item
-- @param table? realItem owned machine
-- @param table? saleItem used machine on sale
-- @return string? text attribute, nil for an item RMS leaves to the game
function RMS_Main.getShopCondition(storeItem, realItem, saleItem)
    if realItem ~= nil then
        local spec = realItem.spec_RealisticMechanicalSystems
        if spec ~= nil and not spec.isUntracked then
            return RMS_Utils.formatShopLastMaintenance(realItem:getNewestMaintenanceDate())
        end
    elseif saleItem ~= nil and getIsRated(storeItem, nil) then
        return RMS_Utils.formatOwnerCare(saleItem.damage)
    end
end

---Keeps the RMS state of a sold machine, trailer or implement on the used offer it becomes
-- @param table saleSystem used vehicle sale system
-- @param function superFunc original function
-- @param table vehicle vehicle sold
-- @return any result what the game's function returns
function RMS_Main.onVehicleWillSell(saleSystem, superFunc, vehicle)
    local spec = vehicle.spec_RealisticMechanicalSystems
    local isMachineFollowed = spec ~= nil and not spec.isUntracked and not spec.isNewToRMS
    if not isMachineFollowed and vehicle.spec_rmsTyreWear == nil then
        return superFunc(saleSystem, vehicle)
    end
    local items = saleSystem:getItems()
    local count = #items
    if isMachineFollowed and vehicle.setDamageAmount ~= nil then
        vehicle:setDamageAmount(RMS_Utils.getOwnerCareDamage(RMS_Utils.getSellerCare(vehicle)), true)
    end
    local result = superFunc(saleSystem, vehicle)
    if #items > count then
        items[#items].rmsState = RealisticMechanicalSystems.saveStateToMemory(vehicle, isMachineFollowed)
    end
    return result
end

---Prices a drawn used offer as RMS will value its machine, the game's margin added
-- @param table saleSystem used vehicle sale system
-- @param function superFunc original function
-- @return table? item used offer
function RMS_Main.generateRandomVehicle(saleSystem, superFunc)
    local item = superFunc(saleSystem)
    local value = item ~= nil and RMS_Utils.getOfferValue(item) or nil
    if value ~= nil then
        item.price = math.floor(value * VehicleSaleSystem.BUYPRICE_FACTOR)
    end
    return item
end

-- numbers the game writes of a used offer, with the units of the offer one of the file is worth
local SALE_NUMBERS = { age = 1, price = 1, damage = 1, wear = 1, timeLeft = 1, operatingTime = 1000 }
-- share of a number the single precision of the file may lose
local SALE_PRECISION = 0.000001

---Tells whether a used offer has the values the game wrote in an entry of the sales file
-- @param table xmlFile sales file
-- @param string key key of the entry
-- @param table item used offer
-- @return boolean isSame true when it has them all
local function getHasEntryValues(xmlFile, key, item)
    if item.xmlFilename ~= xmlFile:getString(key .. "#xmlFilename")
        or (item.isGenerated == true) ~= (xmlFile:getBool(key .. "#isGenerated") == true) then
        return false
    end
    for name, units in pairs(SALE_NUMBERS) do
        local written = (xmlFile:getFloat(key .. "#" .. name) or 0) * units
        if math.abs((item[name] or 0) - written) > math.max(math.abs(written), 1) * SALE_PRECISION then
            return false
        end
    end
    return true
end

---Pairs the entries of the sales file with the used offers, in the order the game keeps for both, each offer once
-- @param table saleSystem used vehicle sale system
-- @param table xmlFile sales file
-- @param function visit called with the key of an entry and its offer, not for an entry the game did not load
local function forEachSaleEntry(saleSystem, xmlFile, visit)
    local paired = {}
    xmlFile:iterate("sales.item", function(_, key)
        for _, item in ipairs(saleSystem:getItems()) do
            if not paired[item] and getHasEntryValues(xmlFile, key, item) then
                paired[item] = true
                visit(key, item)
                return
            end
        end
    end)
end

---
function RMS_Main.saveVehicleSales(saleSystem, superFunc, xmlFilename)
    local isSaved = superFunc(saleSystem, xmlFilename)
    local xmlFile = XMLFile.loadIfExists("rmsVehicleSales", xmlFilename)
    if xmlFile ~= nil then
        forEachSaleEntry(saleSystem, xmlFile, function(key, item)
            if item.rmsState ~= nil then
                xmlFile:setString(key .. "#rmsState", item.rmsState)
            end
        end)
        xmlFile:save()
        xmlFile:delete()
    end
    return isSaved
end

---
function RMS_Main.loadVehicleSales(saleSystem, superFunc, xmlFilename)
    local isLoaded = superFunc(saleSystem, xmlFilename)
    local xmlFile = XMLFile.loadIfExists("rmsVehicleSales", xmlFilename)
    if xmlFile ~= nil then
        forEachSaleEntry(saleSystem, xmlFile, function(key, item)
            item.rmsState = xmlFile:getString(key .. "#rmsState")
        end)
        xmlFile:delete()
    end
    return isLoaded
end

g_storeManager:addSpecType("reliability", "shopListAttributeIconRmsMake", loadIsTracked, getShopReliability, StoreSpecies.VEHICLE)
g_storeManager:addSpecType("serviceAccess", "shopListAttributeIconServiceAccess", nil, getServiceAccess, StoreSpecies.VEHICLE)
g_storeManager:addSpecType("rmsLaunchYear", "shopListAttributeIconRmsLaunchYear", nil, getLaunchYear, StoreSpecies.VEHICLE)

---Moves the entry a test picks to a position of a list
-- @param table list list
-- @param function isEntry test of the entry
-- @param integer position position in the list
local function moveEntry(list, isEntry, position)
    for index, entry in ipairs(list) do
        if isEntry(entry) then
            table.remove(list, index)
            table.insert(list, position, entry)
            return
        end
    end
end

---Inserts the RMS page in the shop menu, after the used sales
-- @param table menu shop menu
-- @param table frame fleet frame
function RMS_Main.insertShopPage(menu, frame)
    local pageName = RMS_FleetPage.PAGE_NAME
    local paging = menu.pagingElement
    local position
    for index, element in ipairs(paging.elements) do
        if element == menu.pageUsedSale then
            position = index + 1
            break
        end
    end

    menu[pageName] = frame
    paging:addElement(frame)
    menu:exposeControlsAsFields(pageName)
    -- PagingElement:addElement appends: element and page go to the position
    moveEntry(paging.elements, function(element) return element == frame end, position)
    moveEntry(paging.pages, function(page) return page.element == frame end, position)
    paging:updateAbsolutePosition()
    paging:updatePageMapping()

    menu:registerPage(frame, position, function() return true end)
    menu:addPageTab(frame, Utils.getFilename("images/menuIcon.png", modDirectory), GuiUtils.getUVs({0, 0, 1024, 1024}))
    menu:rebuildTabList()
end

---Clones the last menu button until the menu holds enough of them
-- @param table menu shop menu
-- @param integer count number of buttons needed
function RMS_Main.ensureMenuButtonCount(menu, count)
    local template = menu.menuButton[#menu.menuButton]
    while #menu.menuButton < count do
        local button = template:clone(menu.buttonsPanel, false, true)
        button:setVisible(false)
        table.insert(menu.menuButton, button)
    end

    menu.buttonsPanel:invalidateLayout()
end

---Adds the RMS page to the shop menu
function RMS_Main:registerShopMenuPage()
    local menu = g_shopMenu
    local frame = RMS_FleetPage.register()
    RMS_Main.insertShopPage(menu, frame)
    RMS_Main.ensureMenuButtonCount(menu, RMS_FleetPage.MENU_BUTTON_COUNT)
    frame:initialize()
end


---Adds an icon and its text to the attributes of the shop configurator
-- @param table screen shop configurator
-- @param string iconProfile profile of the icon
-- @param string text text of the attribute
local function addShopAttribute(screen, iconProfile, text)
    local attribute = screen.attributeItem:clone(screen.attributesLayout)
    attribute:getDescendantByName("icon"):applyProfile(iconProfile)
    attribute:getDescendantByName("text"):setText(text)
end

---Adds reliability, service access and launch year of an owned machine
-- @param table screen shop configurator
-- @param table storeItem store item
-- @param table? vehicle owned machine
function RMS_Main.processAttributeData(screen, storeItem, vehicle)
    local spec = vehicle ~= nil and vehicle.spec_RealisticMechanicalSystems or nil
    if spec == nil or spec.isUntracked then
        return
    end
    local reliability = RealisticMechanicalSystems.getMakeReliability(vehicle, nil)
    addShopAttribute(screen, "shopConfigAttributeIconRmsMake", RMS_Utils.describeReliability(reliability, true))
    addShopAttribute(screen, "shopConfigAttributeIconServiceAccess",
        RMS_Utils.formatServiceAccess(vehicle, storeItem, screen.configurations, true))
    local launchYear = getLaunchYear(storeItem, vehicle)
    if launchYear ~= nil then
        addShopAttribute(screen, "shopConfigAttributeIconRmsLaunchYear", launchYear)
    end
    screen.attributesLayout:invalidateLayout()
end

---
function RMS_Main.populateCellForItemInSection(frame, superFunc, list, section, index, cell)
    superFunc(frame, list, section, index, cell)
    local vehicle = list.id == "vehiclesList" and frame.vehicles[index].vehicle or nil
    local spec = vehicle ~= nil and vehicle.spec_RealisticMechanicalSystems or nil
    if spec == nil or spec.isUntracked then
        return
    end
    local condition, isComplete, isOutdated = vehicle:getReportedCondition()
    local conditionLabel = cell:getAttribute("damage")
    conditionLabel:setText(RMS_Utils.describeCondition(condition, isComplete))
    if isOutdated then
        conditionLabel:setTextColor(unpack(RMS_Utils.COLOR.TEXT_DIM))
    else
        conditionLabel:setTextColor(RMS_Utils.getConditionTint(condition, isComplete))
    end
end

---Keeps the tools on the trolley out of the hand tools menu
-- @param table holder hand tool holder
-- @param function superFunc original function
-- @param table handTool hand tool
-- @return boolean canPickup true when the menu may take it
function RMS_Main.getCanPickupHandToolFromMenu(holder, superFunc, handTool)
    return holder.parent[RMS_BatteryCharger.SPEC_TABLE_NAME] == nil and superFunc(holder, handTool)
end

---Saves a trolley tool still waiting for its holder on that holder
-- @param table handTool hand tool
-- @param table xmlFile savegame file
-- @param string key key of the hand tool
function RMS_Main.saveTrolleyToolHolder(handTool, xmlFile, key)
    local holderId = handTool:getHolder() == nil and handTool.pendingHolderUniqueId or nil
    local holder = holderId ~= nil and g_currentMission.handToolSystem:getHandToolHolderByUniqueId(holderId) or nil
    if holder ~= nil and holder.parent[RMS_BatteryCharger.SPEC_TABLE_NAME] ~= nil then
        xmlFile:setValue(key .. ".holder#uniqueId", holderId)
    end
end

FSBaseMission.onStartMission = Utils.prependedFunction(FSBaseMission.onStartMission, RMS_Main.onStartMission)
VehicleSystem.save = Utils.prependedFunction(VehicleSystem.save, RMS_Config.saveToXMLFile)
FSBaseMission.sendInitialClientState = Utils.appendedFunction(FSBaseMission.sendInitialClientState, function(_, connection, user)
    connection:sendEvent(RMS_SettingsSyncEvent.new())
    RMS_WelcomeEvent.sendToClient(connection, user)
end)
LoadTrigger.update = Utils.overwrittenFunction(LoadTrigger.update, function(trigger, superFunc, dt)
    RMS_ElectricDrive.updateLoadTrigger(trigger, superFunc, dt)
end)
WorkshopScreen.setVehicle = Utils.appendedFunction(WorkshopScreen.setVehicle, RMS_Main.addWorkshopButton)
WorkshopScreen.setVehicle = Utils.appendedFunction(WorkshopScreen.setVehicle, RMS_Main.hookRepaintButton)
WorkshopScreen.setVehicle = Utils.appendedFunction(WorkshopScreen.setVehicle, RMS_Main.holdSaleDuringService)
WorkshopScreen.setVehicle = Utils.appendedFunction(WorkshopScreen.setVehicle, RMS_TyreWorkshop.updateScreenButton)
-- the game binds the open of its own screens before the mods load
ScreenElement.onOpen = Utils.appendedFunction(ScreenElement.onOpen, RMS_Main.onScreenOpen)
ScreenElement.onClose = Utils.appendedFunction(ScreenElement.onClose, RMS_Main.onScreenClose)
WearableRepaintEvent.run = Utils.overwrittenFunction(WearableRepaintEvent.run, RMS_Main.runNativeRepaintEvent)
InGameMenuStatisticsFrame.populateCellForItemInSection = Utils.overwrittenFunction(InGameMenuStatisticsFrame.populateCellForItemInSection, RMS_Main.populateCellForItemInSection)
HandToolHolder.getCanPickupHandToolFromMenu = Utils.overwrittenFunction(HandToolHolder.getCanPickupHandToolFromMenu, RMS_Main.getCanPickupHandToolFromMenu)
HandTool.saveToXMLFile = Utils.appendedFunction(HandTool.saveToXMLFile, RMS_Main.saveTrolleyToolHolder)
ShopConfigScreen.processAttributeData = Utils.appendedFunction(ShopConfigScreen.processAttributeData, RMS_Main.processAttributeData)
ShopConfigScreen.processStoreItemConfigurations = Utils.appendedFunction(
    ShopConfigScreen.processStoreItemConfigurations, RMS_Main.removeShopConfigPaintColors)
ShopConfigScreen.updateData = Utils.prependedFunction(ShopConfigScreen.updateData, RMS_Main.keepShopConfigPaintColors)
ShopConfigScreen.updateData = Utils.appendedFunction(ShopConfigScreen.updateData, RMS_Main.updateShopConfigPaintPrices)
ShopConfigScreen.setConfigPrice = Utils.overwrittenFunction(ShopConfigScreen.setConfigPrice, RMS_Main.setShopConfigPaintPrice)
EconomyManager.getBuyPrice = Utils.overwrittenFunction(EconomyManager.getBuyPrice, RMS_Main.getBuyPaintPrice)
BuyVehicleData.writeStream = Utils.overwrittenFunction(BuyVehicleData.writeStream, RMS_Main.writeBuyVehicleDataPrice)
BuyVehicleData.readStream = Utils.overwrittenFunction(BuyVehicleData.readStream, RMS_Main.readBuyVehicleDataPrice)
VehicleSaleSystem.generateRandomVehicle = Utils.overwrittenFunction(VehicleSaleSystem.generateRandomVehicle, RMS_Main.generateRandomVehicle)
VehicleSaleSystem.onVehicleWillSell = Utils.overwrittenFunction(VehicleSaleSystem.onVehicleWillSell, RMS_Main.onVehicleWillSell)
VehicleSaleSystem.saveToXMLFile = Utils.overwrittenFunction(VehicleSaleSystem.saveToXMLFile, RMS_Main.saveVehicleSales)
VehicleSaleSystem.loadFromXMLFile = Utils.overwrittenFunction(VehicleSaleSystem.loadFromXMLFile, RMS_Main.loadVehicleSales)
AttacherJoints.attachImplementFromInfo = Utils.overwrittenFunction(AttacherJoints.attachImplementFromInfo, function(vehicle, superFunc, info)
    return RMS_TowBar.attachImplementFromInfo(vehicle, superFunc, info)
end)
AttacherJoints.addToPhysics = Utils.overwrittenFunction(AttacherJoints.addToPhysics, function(vehicle, nativeFunc, superFunc)
    return RMS_TowBar.addHolderToPhysics(vehicle, nativeFunc, superFunc)
end)
AttacherJoints.removeFromPhysics = Utils.overwrittenFunction(AttacherJoints.removeFromPhysics, function(vehicle, nativeFunc, superFunc)
    return RMS_TowBar.removeHolderFromPhysics(vehicle, nativeFunc, superFunc)
end)
AttacherJoints.onPreDelete = Utils.prependedFunction(AttacherJoints.onPreDelete, function(vehicle)
    RMS_TowBar.onHolderPreDelete(vehicle)
end)
AttacherJoints.getTotalMass = Utils.overwrittenFunction(AttacherJoints.getTotalMass, function(vehicle, nativeFunc, superFunc, onlyGivenVehicle)
    local mass = nativeFunc(vehicle, superFunc, onlyGivenVehicle)
    if not onlyGivenVehicle then
        mass = mass + RMS_TowBar.getHolderTowedMass(vehicle)
    end
    return mass
end)
Attachable.isDetachAllowed = Utils.overwrittenFunction(Attachable.isDetachAllowed, function(vehicle, superFunc)
    return RMS_TowBar.isDetachAllowed(vehicle, superFunc)
end)


declareSpecializations()

-- the screens read the names the specialization gives
source(g_currentModDirectory .. "gui/RMS_Chart.lua")
source(g_currentModDirectory .. "gui/RMS_WorkshopOrders.lua")
source(g_currentModDirectory .. "gui/RMS_WorkshopPage.lua")
source(g_currentModDirectory .. "gui/RMS_ConditionCardFrame.lua")
source(g_currentModDirectory .. "gui/RMS_GreasePinFrame.lua")
source(g_currentModDirectory .. "gui/RMS_WorkshopStatusFrame.lua")
source(g_currentModDirectory .. "gui/RMS_ReportFrame.lua")
source(g_currentModDirectory .. "gui/RMS_WorkshopSummaryFrame.lua")
source(g_currentModDirectory .. "gui/RMS_WorkshopDiagnosticFrame.lua")
source(g_currentModDirectory .. "gui/RMS_WorkshopInterventionsFrame.lua")
source(g_currentModDirectory .. "gui/RMS_WorkshopRecordFrame.lua")
source(g_currentModDirectory .. "gui/RMS_WorkshopWindow.lua")
source(g_currentModDirectory .. "gui/RMS_FootCheckWindow.lua")
source(g_currentModDirectory .. "gui/RMS_TyreWindow.lua")
source(g_currentModDirectory .. "gui/RMS_LeaseReturnWindow.lua")
source(g_currentModDirectory .. "gui/RMS_FleetPage.lua")
source(g_currentModDirectory .. "gui/RMS_DiagnosticScreen.lua")
source(g_currentModDirectory .. "gui/RMS_SettingsSection.lua")
source(g_currentModDirectory .. "gui/RMS_Gui.lua")


-- its multiples share out a unit evenly, however many they are
local GOLDEN_RATIO = 0.618034

RMS_Main.vehicles = {}
RMS_Main.numAddedVehicles = 0

---Puts a machine in the rounds, its first step counted from now, its phase away from those of the machines before it
-- @param table vehicle vehicle
function RMS_Main.addVehicle(vehicle)
    local spec = vehicle.spec_RealisticMechanicalSystems
    RMS_Main.vehicles[vehicle.uniqueId], RMS_Main.numAddedVehicles = vehicle, RMS_Main.numAddedVehicles + 1
    spec.roundStepTime, spec.roundPhase = RMS_Main.roundTime, RMS_Main.numAddedVehicles * GOLDEN_RATIO % 1
end

---Takes a machine out of the rounds
-- @param table vehicle vehicle
function RMS_Main.removeVehicle(vehicle)
    local id = vehicle.uniqueId
    if RMS_Main.vehicles[id] ~= nil then
        RMS_Main.vehicles[id] = nil
    end
end
RMS_Main.roundTime = 0
RMS_Main.isOpenNow = true
MessageType.RMS_WORKSHOP_HOURS_CHANGED = nextMessageTypeId()
RMS_Main.weatherNow = WeatherType.SUN

---Tells whether the time of day falls within the opening hours
-- @return boolean isOpen true within the opening hours
function RMS_Main:evaluateWorkshopState()
    local hour = g_currentMission.environment.dayTime / 3600000
    local hours = RMS_Config.WORKSHOPS
    return hour >= hours.OPENING_HOUR and hour < hours.CLOSING_HOUR
end

---Returns how much of a stretch of game time falls within the opening hours
-- @param float endTime world time the stretch ends at (ms)
-- @param float duration length of the stretch (ms)
-- @return float openTime time within the opening hours (ms)
function RMS_Main.getWorkshopOpenTime(endTime, duration)
    local dayMs, hourMs = 24 * 3600000, 3600000
    local startTime = endTime - duration
    local openTime = 0
    for day = math.floor(startTime / dayMs), math.floor(endTime / dayMs) do
        local dayStart = day * dayMs
        local opening, closing = dayStart + RMS_Config.WORKSHOPS.OPENING_HOUR * hourMs, dayStart + RMS_Config.WORKSHOPS.CLOSING_HOUR * hourMs
        openTime = openTime + math.max(math.min(endTime, closing) - math.max(startTime, opening), 0)
    end
    return openTime
end

-- setting keeping each workshop type open around the clock
RMS_Main.ALWAYS_OPEN_SETTINGS = {
    DEALER = "DEALER_ALWAYS_OPEN",
    MOBILE = "MOBILE_ALWAYS_OPEN",
    OWN = "OWN_ALWAYS_OPEN"
}

---Tells whether a workshop type ignores the opening hours
-- @param string? workshopKind workshop
-- @return boolean isAlwaysOpen true when it ignores them
function RMS_Main:getIsWorkshopAlwaysOpen(workshopKind)
    for name, setting in pairs(RMS_Main.ALWAYS_OPEN_SETTINGS) do
        if RealisticMechanicalSystems.WORKSHOP[name] == workshopKind then
            return RMS_Config.WORKSHOPS[setting]
        end
    end
    return false
end

---Tells whether a workshop type accepts a service now
-- @param string? workshopKind workshop
-- @return boolean isOpen true when it accepts one
function RMS_Main:getIsWorkshopOpen(workshopKind)
    return self.isOpenNow or self:getIsWorkshopAlwaysOpen(workshopKind)
end


---Recomputes the workshop state at once and tells the windows
-- @param boolean? tellsAnyway true to tell them even unchanged
function RMS_Main:forceWorkshopUpdate(tellsAnyway)
    local isOpen = self:evaluateWorkshopState()
    if isOpen == self.isOpenNow and not tellsAnyway then
        return
    end
    self.isOpenNow = isOpen
    g_messageCenter:publish(MessageType.RMS_WORKSHOP_HOURS_CHANGED, isOpen)
end

---
function RMS_Main:onPeriodChanged()
    RMS_DiagnosticTool.advanceLicences()
    for _, vehicle in pairs(g_currentMission.vehicleSystem.vehicles) do
        if vehicle.spec_rmsImplementGreasing ~= nil then
            RMS_Greasing.onPeriodChanged(vehicle)
        end
    end
end

---
function RMS_Main:onDayChanged()
    for _, vehicle in pairs(self.vehicles) do
        if not vehicle.spec_RealisticMechanicalSystems.isUntracked then
            RMS_Greasing.onDayChanged(vehicle)
        end
    end
    for _, vehicle in pairs(g_currentMission.vehicleSystem.vehicles) do
        if vehicle.spec_rmsImplementGreasing ~= nil then
            RMS_Greasing.onDayChanged(vehicle)
        end
    end
end

---
function RMS_Main:onHourChanged()
    self:forceWorkshopUpdate()
    if not g_currentMission:getIsServer() then
        return
    end
    for _, vehicle in pairs(g_currentMission.vehicleSystem.vehicles) do
        if vehicle.spec_rmsImplementGreasing ~= nil then
            RMS_Greasing.onHourChanged(vehicle)
        end
    end
    for _, vehicle in pairs(self.vehicles) do
        local spec = vehicle.spec_RealisticMechanicalSystems
        if not spec.isUntracked and not vehicle:getIsOperating() then
            spec.isSheltered = vehicle:isSheltered()
        end
    end
end

---
function RMS_Main:onMinuteChanged()
    self.weatherNow = g_currentMission.environment.weather:getCurrentWeatherType()
end

---Steps a tracked machine up to now, at its turn or before a change the time already passed must not count;
-- nothing on a client, whose rounds never start
-- @param table vehicle vehicle
function RMS_Main.settleVehicle(vehicle)
    local spec = vehicle.spec_RealisticMechanicalSystems
    if RMS_Main.vehicles[vehicle.uniqueId] ~= vehicle or spec.roundStepTime >= RMS_Main.roundTime then
        return
    end
    local dt = RMS_Main.roundTime - spec.roundStepTime
    spec.roundStepTime = RMS_Main.roundTime
    if not spec.isUntracked then
        vehicle:runRoundStep(dt)
    end
end

---Tells whether a machine is in use: switched on, driven, in the workshop, or wired to something
-- @param table vehicle vehicle
-- @return boolean isInUse false on a machine left parked
local function getIsInUse(vehicle)
    local spec = vehicle.spec_RealisticMechanicalSystems
    return vehicle:getMotorState() ~= MotorState.OFF or vehicle:getIsControlled() or vehicle:getIsInWorkshop()
        or spec.batteryCharger ~= nil or spec.linkedPowerSource ~= nil or spec.diagnosticTool ~= nil
        or RMS_ElectricDrive.getIsCharging(vehicle)
end

---Steps each machine at its turn, the phases spreading the turns over the frames
-- @param float dt time of the frame (ms)
function RMS_Main:updateRound(dt)
    self.roundTime = self.roundTime + dt
    for _, vehicle in pairs(self.vehicles) do
        local spec = vehicle.spec_RealisticMechanicalSystems
        local delay = getIsInUse(vehicle) and RMS_Config.ROUND_STEP_MS or RMS_Config.ROUND_PARKED_STEP_MS
        local turn = math.floor(self.roundTime / delay + spec.roundPhase)
        if turn ~= spec.roundTurn then
            spec.roundTurn = turn
            RMS_Main.settleVehicle(vehicle)
        end
    end
end

---
function RMS_Main:update(dt)
    RMS_Utils.applyAwaitedStates()
    for _, vehicle in pairs(g_currentMission.vehicleSystem.vehicles) do
        local spec = vehicle.spec_RealisticMechanicalSystems
        if spec ~= nil and not spec.isUntracked and vehicle.isActive ~= true then
            if vehicle:getMotorState() == MotorState.ON then
                vehicle:raiseActive()
                -- a sleeping vehicle never runs the game's motor stop timer
                if vehicle.isServer and getIsSleeping(vehicle.rootNode) then
                    vehicle.spec_motorized.motorStopTimer = vehicle.spec_motorized.motorStopTimerDuration
                end
            elseif vehicle.isClient and RMS_Exhaust.getIsStoppedHeatInSight(vehicle) then
                vehicle:raiseActive()
            end
        end
    end

    RMS_Hitch.update(dt)
    RMS_TrailerHold.update(dt)
    RMS_HitchHand.update(dt)
    if g_currentMission:getIsServer() then
        self:updateRound(dt)
    end
end

---
function RMS_Main:loadMap()
    RMS_Gui.loadResources()
    RMS_Gui.loadFrames()
    RMS_Config.loadFromXMLFile()
    RMS_Config.loadPlayerSettings()
    self:registerShopMenuPage()

    g_messageCenter:subscribe(MessageType.HOUR_CHANGED, self.onHourChanged, self)
    g_messageCenter:subscribe(MessageType.MINUTE_CHANGED, self.onMinuteChanged, self)
    if g_currentMission:getIsServer() then
        g_messageCenter:subscribe(MessageType.PERIOD_CHANGED, self.onPeriodChanged, self)
        g_messageCenter:subscribe(MessageType.DAY_CHANGED, self.onDayChanged, self)
    end
    local harvestApi = RMS_Utils.getHarvestModApi()
    if harvestApi ~= nil and harvestApi.registerWearProvider ~= nil then
        harvestApi.registerWearProvider(RealisticMechanicalSystems.HARVEST_WEAR_PROVIDER)
    end

    local soundsXmlFile = loadXMLFile("rmsInterfaceSounds", Utils.getFilename("sounds/rms_sounds.xml", modDirectory))
    self.samples = {
        serviceDone2D = g_soundManager:loadSample2DFromXML(soundsXmlFile, "sounds", "serviceDone2D", modDirectory, 1, AudioGroup.GUI)
    }
    delete(soundsXmlFile)
end

---
function RMS_Main:deleteMap()
    g_messageCenter:unsubscribe(MessageType.PERIOD_CHANGED, self)
    g_messageCenter:unsubscribe(MessageType.DAY_CHANGED, self)
    g_messageCenter:unsubscribe(MessageType.HOUR_CHANGED, self)
    g_messageCenter:unsubscribe(MessageType.MINUTE_CHANGED, self)
    RMS_Gui.deleteScreens()
    g_soundManager:deleteSamples(self.samples)
end

addModEventListener(RMS_Main)
