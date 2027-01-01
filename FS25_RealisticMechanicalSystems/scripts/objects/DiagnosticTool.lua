-- Copyright © 2026 Squallqt. All rights reserved.

---Diagnostic PC of the trolley: plugging, scan and licence
RMS_DiagnosticTool = {}
RMS_DiagnosticTool.SPEC_NAME = "FS25_RealisticMechanicalSystems.rmsDiagnosticTool"
RMS_DiagnosticTool.SPEC_TABLE_NAME = "spec_" .. RMS_DiagnosticTool.SPEC_NAME
RMS_DiagnosticTool.CONFIGURATION = "rmsDiagnosticPc"
RMS_DiagnosticTool.PC_OPTION = 2
RMS_DiagnosticTool.LICENCE_MONTHS = 12
RMS_DiagnosticTool.ACTION = { PLUG = 1, SCAN = 3, RENEW = 4, CLEAR = 5, REGENERATE = 6, STOP_REGENERATION = 7,
    ACTIVATE = 8, DEACTIVATE = 9, READ = 10 }
RMS_DiagnosticTool.SCAN = { NONE = 0, RUNNING = 1, DONE = 2, INTERRUPTED = 3 }
RMS_DiagnosticTool.SCAN_IF_NEEDED = "ifNeeded"
RMS_DiagnosticTool.PLUG_AND_SCAN = "scan"

local CONFIGURATION_KEY = "vehicle.rmsDiagnosticTool.rmsDiagnosticPcConfigurations.rmsDiagnosticPcConfiguration"
local WORN_PARTS = { ELECTRIC_MOTOR_BEARING_WEAR = true }
local getIsAlive = RMS_BatteryCharger.getIsAlive
local actuatingTools = {}

---Returns the diagnostic specialization of a vehicle, nil without one
-- @param table vehicle vehicle
-- @return table? spec diagnostic specialization
local function getSpec(vehicle)
    return vehicle[RMS_DiagnosticTool.SPEC_TABLE_NAME]
end

---Starts a licence ending a year from today, on the same day of the month
-- @param table spec diagnostic specialization
local function startLicence(spec)
    spec.licenceMonths = RMS_DiagnosticTool.LICENCE_MONTHS
    spec.licenceDay = g_currentMission.environment.currentDayInPeriod
end

---Lights the screen of the PC while it is plugged
-- @param table spec diagnostic specialization
local function writeScreen(spec)
    local isPlugged = spec.target ~= nil or spec.targetObjectId ~= nil
    setVisibility(spec.screenOn, isPlugged)
    setVisibility(spec.screenOff, not isPlugged)
end

---
function RMS_DiagnosticTool.prerequisitesPresent(specializations)
    return SpecializationUtil.hasSpecialization(RMS_BatteryCharger, specializations)
end

---
function RMS_DiagnosticTool.initSpecialization()
    if g_iconGenerator == nil then
        g_vehicleConfigurationManager:addConfigurationType(RMS_DiagnosticTool.CONFIGURATION,
            g_i18n:getText("rms_diagnostic_configuration"), "rmsDiagnosticTool", VehicleConfigurationItem)
    end
    local schema = Vehicle.xmlSchema
    schema:setXMLSpecializationType("RMSDiagnosticTool")
    ObjectChangeUtil.registerObjectChangeXMLPaths(schema, CONFIGURATION_KEY .. "(?)")
    schema:setXMLSpecializationType()
    Vehicle.xmlSchemaSavegame:register(XMLValueType.STRING, "vehicles.vehicle(?)." .. RMS_DiagnosticTool.SPEC_NAME
        .. "#targetUniqueId", "Machine the PC is plugged into")
    Vehicle.xmlSchemaSavegame:register(XMLValueType.INT, "vehicles.vehicle(?)." .. RMS_DiagnosticTool.SPEC_NAME
        .. "#licenceMonths", "Months left on the paid licence")
    Vehicle.xmlSchemaSavegame:register(XMLValueType.INT, "vehicles.vehicle(?)." .. RMS_DiagnosticTool.SPEC_NAME
        .. "#licenceDay", "Day of the month the licence ends on")
end

---
function RMS_DiagnosticTool.registerEventListeners(vehicleType)
    for _, name in ipairs({ "onLoad", "onDelete", "onUpdate", "saveToXMLFile", "onReadStream", "onWriteStream",
        "onReadUpdateStream", "onWriteUpdateStream" }) do
        SpecializationUtil.registerEventListener(vehicleType, name, RMS_DiagnosticTool)
    end
end

---
function RMS_DiagnosticTool:onLoad(savegame)
    local spec = self[RMS_DiagnosticTool.SPEC_TABLE_NAME]
    local option = self.configurations[RMS_DiagnosticTool.CONFIGURATION] or 1
    ObjectChangeUtil.updateObjectChanges(self.xmlFile, CONFIGURATION_KEY, option, self.components, self)
    spec.hasPc = option == RMS_DiagnosticTool.PC_OPTION
    spec.targetUniqueId = ""
    spec.scanState = RMS_DiagnosticTool.SCAN.NONE
    spec.scanFaults = {}
    spec.scanCodes = {}
    spec.checkTime = 0
    spec.screenOn = I3DUtil.indexToObject(self.components, "diagnosticScreenOn", self.i3dMappings)
    spec.screenOff = I3DUtil.indexToObject(self.components, "diagnosticScreenOff", self.i3dMappings)
    spec.pcRoot = I3DUtil.indexToObject(self.components, "diagnosticPcRoot", self.i3dMappings)
    writeScreen(spec)
    spec.dirtyFlag = self:getNextDirtyFlag()
    if savegame ~= nil then
        local key = savegame.key .. "." .. RMS_DiagnosticTool.SPEC_NAME
        if not savegame.resetVehicles then
            spec.targetUniqueId = savegame.xmlFile:getValue(key .. "#targetUniqueId", "")
        end
        spec.licenceMonths = savegame.xmlFile:getValue(key .. "#licenceMonths", RMS_DiagnosticTool.LICENCE_MONTHS)
        spec.licenceDay = savegame.xmlFile:getValue(key .. "#licenceDay", 1)
    else
        startLicence(spec)
    end
    if spec.targetUniqueId ~= "" then
        self:raiseActive()
    end
end

---Called on deleting, unplugging the PC, also before onLoad when the game is left during loading
function RMS_DiagnosticTool:onDelete()
    if self.isServer and self[RMS_DiagnosticTool.SPEC_TABLE_NAME].dirtyFlag ~= nil then
        RMS_DiagnosticTool.unplug(self)
    end
    actuatingTools[self] = nil
end

---Returns the length of its cable the PC needs to reach the cab of a machine, and where it goes in
-- @param table tool trolley
-- @param table target machine
-- @param table? sill place it already goes in by
-- @return float length length (m), math.huge far from the machine
-- @return table? place place of the sill it goes in by, nil far from the machine
-- @return table? side side of the machine
function RMS_DiagnosticTool.getCableLength(tool, target, sill)
    return RMS_BatteryPosts.getLengthToCab(target, tool, tool.i3dMappings.diagnosticOutlet.nodeId, sill)
end

---Returns why the PC may not be plugged into a machine, "ok" when it may
-- @param table tool trolley
-- @param table? target machine
-- @param boolean? hasReach true when its cable is known to reach
-- @return string result "ok" or an error code
function RMS_DiagnosticTool.validate(tool, target, hasReach)
    if not getIsAlive(tool) or not getIsAlive(target) then
        return "unavailable"
    end
    local targetSpec = target.spec_RealisticMechanicalSystems
    if targetSpec == nil or targetSpec.isUntracked then
        return "unavailable"
    end
    local accessHandler = g_currentMission.accessHandler
    if not accessHandler:canFarmAccess(tool:getOwnerFarmId(), target) and not accessHandler:canFarmAccess(target:getOwnerFarmId(), tool) then
        return "access"
    end
    if not hasReach and RMS_DiagnosticTool.getCableLength(tool, target) > RMS_Hose.KINDS.DIAGNOSTIC.length then
        return "distance"
    end
    if not RMS_DiagnosticTool.getHasControllers(target) then
        return "electronics"
    end
    if tool[RMS_DiagnosticTool.SPEC_TABLE_NAME].target ~= target and math.abs(target:getLastSpeed()) > RMS_BatteryCharger.STOPPED_SPEED then
        return "moving"
    end
    local other = RMS_DiagnosticTool.getConnectedTool(target)
    if other ~= nil and other ~= tool then
        return "busy"
    end
    return "ok"
end

---Plugs the PC of a trolley into a machine, on the server
-- @param table tool trolley
-- @param table target machine
-- @return string result "ok" or an error code
function RMS_DiagnosticTool.plug(tool, target)
    local reason = RMS_DiagnosticTool.validate(tool, target)
    if reason ~= "ok" then
        return reason
    end
    local spec = tool[RMS_DiagnosticTool.SPEC_TABLE_NAME]
    if spec.target == target then
        -- a second order for the machine already plugged, two players asking at once, keeps the plug and its scan
        return "ok"
    end
    RMS_DiagnosticTool.unplug(tool)
    spec.target = target
    spec.targetUniqueId = target:getUniqueId()
    target.spec_RealisticMechanicalSystems.diagnosticTool = tool
    writeScreen(spec)
    tool:raiseDirtyFlags(spec.dirtyFlag)
    tool:raiseActive()
    return "ok"
end

---Unplugs the PC of a trolley, on the server
-- @param table tool trolley
function RMS_DiagnosticTool.unplug(tool)
    RMS_DiagnosticTool.endActuation(tool)
    local spec = tool[RMS_DiagnosticTool.SPEC_TABLE_NAME]
    local target = spec.target
    if target ~= nil then
        target.spec_RealisticMechanicalSystems.fuelReading.isForcedRegeneration = false
        if target.spec_RealisticMechanicalSystems.diagnosticTool == tool then
            target.spec_RealisticMechanicalSystems.diagnosticTool = nil
        end
    end
    if target ~= nil or spec.targetUniqueId ~= "" then
        spec.target, spec.targetUniqueId = nil, ""
        spec.scanState, spec.scanFaults, spec.scanCodes = RMS_DiagnosticTool.SCAN.NONE, {}, {}
        writeScreen(spec)
        tool:raiseDirtyFlags(spec.dirtyFlag)
        tool:raiseActive()
    end
end

---Finds the trolley whose PC is plugged into a machine
-- @param table target machine
-- @return table? tool trolley, nil for none
function RMS_DiagnosticTool.getConnectedTool(target)
    local targetSpec = target.spec_RealisticMechanicalSystems
    if getIsAlive(targetSpec.diagnosticTool) then
        return targetSpec.diagnosticTool
    end
    if not target.isServer then
        for _, tool in pairs(g_currentMission.vehicleSystem.vehicles) do
            local spec = getSpec(tool)
            if spec ~= nil and getIsAlive(tool) and RMS_Utils.getConnectedObject(spec) == target then
                return tool
            end
        end
    end
    return nil
end

---Returns the root node of the PC a trolley carries, nil without the PC
-- @param table tool trolley
-- @return entityId? node root node of the PC
function RMS_DiagnosticTool.getPcRoot(tool)
    local spec = tool[RMS_DiagnosticTool.SPEC_TABLE_NAME]
    return spec.hasPc and spec.pcRoot or nil
end

---Returns the machine the PC is plugged into, nil without one
-- @param table tool trolley
-- @return table? target machine
function RMS_DiagnosticTool.getTarget(tool)
    local target = RMS_Utils.getConnectedObject(tool[RMS_DiagnosticTool.SPEC_TABLE_NAME])
    return getIsAlive(target) and target or nil
end

---Returns the log text of stored codes, each with its state
-- @param table entries fault memory entries
-- @return table readings log texts
local function getStoredReadings(entries)
    local readings = {}
    for _, entry in ipairs(entries) do
        table.insert(readings, string.format("%s:%d:%d:%s:%d", entry.ecu, entry.spn, entry.fmi, entry.isActive and "A" or "I", entry.count))
    end
    return readings
end

---Logs an operation of the PC on a machine, shown in its record
-- @param table target machine
-- @param string readingKind RealisticMechanicalSystems.LOG_DIAGNOSTIC_READING or LOG_DIAGNOSTIC_CLEAR
-- @param table readings log texts of the codes
local function addDiagnosticToLog(target, readingKind, readings)
    target:recordServiceEntry(readingKind, table.concat(readings, ","), "NONE", 0, true)
    local log = target.spec_RealisticMechanicalSystems.serviceRecords
    local entry = log[#log]
    entry.isVisible = true
    entry.location = "UNKNOWN"
    entry.stateThen.faultsTreated = {}
    RMS_LogEntrySyncEvent.sendToClients(target, entry)
end

---Marks found the faults whose code names the part only the PC locates, worn parts excepted, among the codes it read
-- @param table target machine
-- @param table readCodes codes of the memory the PC read
local function markLocatedFaultsFound(target, readCodes)
    local breakdowns = target:getMachineFaults()
    local isFound = false
    local isRead = {}
    for _, code in ipairs(readCodes) do
        isRead[string.format("%s %d %d", code.ecu, code.spn, code.fmi)] = true
    end
    for _, entry in ipairs(RMS_DiagnosticTool.readFaultCodes(target)) do
        local isCodeRead = entry.spn ~= nil and isRead[string.format("%s %d %d", entry.ecu, entry.spn, entry.fmi)]
        local breakdown = isCodeRead and breakdowns[entry.faultId] or nil
        if breakdown ~= nil and breakdown.isActive and not breakdown.isVisible and not WORN_PARTS[entry.faultId]
            and RealisticMechanicalSystems.getBreakdownNeedsDiagnosticTool(entry.faultId) then
            breakdown.isVisible = true
            isFound = true
        end
    end
    if isFound then
        RealisticMechanicalSystems.raiseRMSDirty(target, RealisticMechanicalSystems.SYNC_GROUP.BREAKDOWNS)
    end
end

---
function RMS_DiagnosticTool:onUpdate(dt)
    local spec = self[RMS_DiagnosticTool.SPEC_TABLE_NAME]
    if self.isClient and spec.hasPc then
        RMS_TrolleyCables.showDiagnostic(self, RMS_DiagnosticTool.getTarget(self))
    end
    if not self.isServer then
        if spec.targetObjectId ~= nil then
            self:raiseActive()
        end
        return
    end
    if spec.target == nil and spec.targetUniqueId ~= "" then
        local system = g_currentMission.vehicleSystem
        local target = system:getVehicleByUniqueId(spec.targetUniqueId)
        if system.loadedVehicles == nil and RMS_BatteryPosts.getIsReady(target) then
            spec.targetUniqueId = ""
            if target ~= nil then
                RMS_DiagnosticTool.plug(self, target)
            else
                self:raiseDirtyFlags(spec.dirtyFlag)
            end
        else
            self:raiseActive()
        end
    elseif spec.target ~= nil then
        spec.checkTime = spec.checkTime + dt
        local isDue = spec.checkTime >= RMS_BatteryCharger.CHECK_INTERVAL
        if isDue then
            spec.checkTime = 0
        end
        if not getIsAlive(spec.target) or isDue and RMS_DiagnosticTool.validate(self, spec.target) ~= "ok" then
            RMS_DiagnosticTool.unplug(self)
        else
            if spec.scanState == RMS_DiagnosticTool.SCAN.RUNNING then
                if not RMS_DiagnosticTool.getIsPowered(spec.target) then
                    spec.scanState = RMS_DiagnosticTool.SCAN.INTERRUPTED
                    self:raiseDirtyFlags(spec.dirtyFlag)
                elseif g_currentMission.time - spec.scanStartTime >= RMS_Config.DIAGNOSTIC.SCAN_DURATION_MS then
                    spec.scanState = RMS_DiagnosticTool.SCAN.DONE
                    local readings = getStoredReadings(spec.scanCodes)
                    for _, fault in ipairs(spec.scanFaults) do
                        table.insert(readings, fault.faultId .. ":" .. (fault.isCritical and "1" or "0"))
                    end
                    addDiagnosticToLog(spec.target, RealisticMechanicalSystems.LOG_DIAGNOSTIC_READING, readings)
                    if RMS_DiagnosticTool.getIsLicenceValid(self) then
                        markLocatedFaultsFound(spec.target, spec.scanCodes)
                    end
                    self:raiseDirtyFlags(spec.dirtyFlag)
                end
            end
            local fuelReading = spec.target.spec_RealisticMechanicalSystems.fuelReading
            if fuelReading.isForcedRegeneration and math.abs(spec.target:getLastSpeed()) > RMS_BatteryCharger.STOPPED_SPEED then
                fuelReading.isForcedRegeneration = false
            end
            RMS_DiagnosticTool.updateActuation(self)
            self:raiseActive()
        end
    end
end

---Tells whether a machine is a tractor with a continuously variable transmission
-- @param table target machine
-- @return boolean isCVTTractor true for one
local function getIsCVTTractor(target)
    return RMS_Utils.hasSteplessGearbox(target) and RMS_Drivetrain.getIsInCategories(target, RMS_Fluids.TRACTOR_CATEGORIES)
end

---Tells whether a machine carries controllers the PC can read
-- @param table target machine
-- @return boolean hasControllers true when the PC can read it
function RMS_DiagnosticTool.getHasControllers(target)
    local spec = target.spec_RealisticMechanicalSystems
    return RMS_Utils.getHasControllers(spec.isElectricMachine, target.spec_motorized.consumersByFillTypeName.DEF ~= nil,
        spec.year, getIsCVTTractor, target)
end

local FIRST_CYLINDER_SPN, LAST_CYLINDER_SPN = 1323, 1325

---Returns the name of a suspect parameter
-- @param integer spn suspect parameter number
-- @return string name name of the parameter
function RMS_DiagnosticTool.getSpnName(spn)
    if spn >= FIRST_CYLINDER_SPN and spn <= LAST_CYLINDER_SPN then
        return string.format(g_i18n:getText("rms_diagnostic_spn_cylinder"), spn - FIRST_CYLINDER_SPN + 1)
    end
    return g_i18n:getText("rms_diagnostic_spn_" .. spn)
end

---Returns why the controllers of a machine do not answer, on the server and on a client
-- @param table target machine
-- @return string? reason "power" with the battery isolator open, "current" with the wiring cut, "battery" with nothing else feeding, nil when they answer
function RMS_DiagnosticTool.getPowerFault(target)
    if target.spec_RealisticMechanicalSystems.batteryIsolated then
        return "power"
    end
    if not RMS_Electrical.getIsUnpowered(target) then
        return nil
    end
    return RMS_Electrical.getIsWiringCut(target) and "current" or "battery"
end

---Tells whether the controllers of a machine answer the PC
-- @param table target machine
-- @return boolean isPowered true when they answer
function RMS_DiagnosticTool.getIsPowered(target)
    return RMS_DiagnosticTool.getPowerFault(target) == nil
end

---Returns the engine speed the controllers read: running, turned by the starter, or still
-- @param table vehicle machine
-- @return float rpm engine speed (rpm)
function RMS_DiagnosticTool.getEngineSpeed(vehicle)
    if vehicle:getMotorState() == MotorState.ON then
        return math.max(0, vehicle:getMotorRpmReal())
    end
    if RMS_Start.getIsCranking(vehicle) then
        return RMS_Electrical.getCrankingRpm(vehicle, RMS_Electrical.getCrankingSpeed(vehicle))
    end
    return 0
end

---Returns the engine load the controllers read, none unless the engine runs
-- @param table vehicle machine
-- @return float load load, 0 to 1
function RMS_DiagnosticTool.getEngineLoad(vehicle)
    if vehicle:getMotorState() ~= MotorState.ON then
        return 0
    end
    return math.clamp(RMS_Utils.getEngineLoadShare(vehicle), 0, 1)
end

---Returns the engine oil pressure the controllers read, nil on a machine without engine oil
-- @param table vehicle machine
-- @return float? pressure oil pressure (kPa)
function RMS_DiagnosticTool.getOilPressure(vehicle)
    return RMS_Fluids.hasCircuit(vehicle, "crankcaseOil") and vehicle.spec_RealisticMechanicalSystems.oilPressure or nil
end

local FULL_BUS_ECUS = { STEERING = true, LIGHTING = true }
local TRACTOR_BUS_ECUS = { BRAKES = true, SUSPENSION = true, ARMREST = true }
local LARGE_TRACTORS = { TRACTORSL = true }

---Tells whether a machine carries the controllers of a full bus: a tractor or a harvester of that generation
-- @param table target machine
-- @return boolean hasFullBus true when it does
function RMS_DiagnosticTool.getHasFullBus(target)
    local isHarvester = RMS_Drivetrain.getHarvestKind(target) ~= nil
    if not isHarvester and not RMS_Drivetrain.getIsInCategories(target, RMS_Fluids.TRACTOR_CATEGORIES)
        or not RMS_DiagnosticTool.getHasControllers(target) then
        return false
    end
    return target.spec_RealisticMechanicalSystems.year >= RMS_Config.DIAGNOSTIC.FULL_BUS_YEAR
            and (isHarvester or RMS_Drivetrain.getIsInCategories(target, LARGE_TRACTORS))
        or RMS_Exhaust.getIsVehicleStageIV(target) or RMS_Exhaust.getIsVehicleStageV(target)
end

---Tells whether a machine offers an ISOBUS socket to its implements
-- @param table target machine
-- @return boolean hasSocket true with one
function RMS_DiagnosticTool.getHasIsobusSocket(target)
    local spec = target.spec_connectionHoses
    for _, socket in ipairs(spec ~= nil and spec.targetNodes or {}) do
        if socket.type ~= nil and string.lower(socket.type) == "isobus" then
            return true
        end
    end
    return false
end

---Tells whether a machine carries a controller
-- @param table target machine
-- @param string ecu controller
-- @return boolean isCarried true when it does
local function getIsControllerCarried(target, ecu)
    local isElectric = target.spec_RealisticMechanicalSystems.isElectricMachine
    if ecu == "ENGINE" then
        return RMS_Utils.getUsesEngineECUProfile(target)
    elseif ecu == "VALVES" then
        return isElectric or RMS_Utils.getUsesEngineECUProfile(target)
    elseif ecu == "TRANSMISSION" then
        local motor = target:getMotor()
        return not isElectric
            and (RMS_Utils.hasAddonGearbox(target) or motor.minForwardGearRatio ~= nil or RMS_Utils.getIsPowershift(motor))
    elseif FULL_BUS_ECUS[ecu] then
        return RMS_DiagnosticTool.getHasFullBus(target)
    elseif TRACTOR_BUS_ECUS[ecu] then
        return RMS_DiagnosticTool.getHasFullBus(target) and RMS_Drivetrain.getIsInCategories(target, RMS_Fluids.TRACTOR_CATEGORIES)
    elseif ecu == "ISOBUS" then
        return RMS_DiagnosticTool.getHasIsobusSocket(target)
    end
    return true
end

---Returns the controller holding a code on a machine, the first it carries, nil when it carries none
-- @param table target machine
-- @param table code fault code of the breakdown
-- @return string? ecu controller
local function getCarriedController(target, code)
    if code.ecus == nil then
        return getIsControllerCarried(target, code.ecu) and code.ecu or nil
    end
    for _, ecu in ipairs(code.ecus) do
        if getIsControllerCarried(target, ecu) then
            return ecu
        end
    end
    return nil
end

---Returns the controller and parameter of a code on a machine, nil when none reports it, and the code of the name variant
-- @param table target machine
-- @param table code fault code of the breakdown
-- @param string faultId breakdown
-- @return string? ecu controller
-- @return integer? spn suspect parameter number
-- @return table code fault code of the name variant of the breakdown on the machine
local function getCodeController(target, code, faultId)
    if code.variants ~= nil then
        code = code.variants[RMS_Utils.getBreakdownNameVariant(target, RMS_Breakdowns.DEFINITIONS[faultId])] or code
    end
    local ecu = getCarriedController(target, code)
    return ecu, ecu ~= nil and code.spn or nil, code
end

---Tells whether a breakdown is seen by a controller the machine carries, true for one seen without a controller
-- @param table target machine
-- @param string faultId breakdown
-- @param table breakdown state of the breakdown
-- @return boolean isCarried true when a controller sees it or none is needed
function RMS_DiagnosticTool.getIsFaultControllerCarried(target, faultId, breakdown)
    if RMS_Breakdowns.DEFINITIONS[faultId].seenBy == nil then
        return true
    end
    local code = RMS_Config.DIAGNOSTIC.FAULT_CODES[faultId]
    if code.branches ~= nil and code.branches[breakdown.branch] ~= nil then
        code = code.branches[breakdown.branch]
    end
    return RMS_DiagnosticTool.getHasControllers(target) and getCodeController(target, code, faultId) ~= nil
end

---Returns the code a breakdown reports on a machine, or its system without a code
-- @param table target machine
-- @param string faultId breakdown
-- @param boolean isCritical true for the critical failure mode
-- @return table entry fault entry
function RMS_DiagnosticTool.getFaultEntry(target, faultId, isCritical)
    local code = RMS_Config.DIAGNOSTIC.FAULT_CODES[faultId]
    local breakdown = target:getMachineFaults()[faultId]
    if code ~= nil and code.branches ~= nil and breakdown ~= nil and code.branches[breakdown.branch] ~= nil then
        code = code.branches[breakdown.branch]
    end
    local ecu, spn
    if code ~= nil then
        ecu, spn, code = getCodeController(target, code, faultId)
    end
    if ecu == nil then
        local definition = RMS_Breakdowns.DEFINITIONS[faultId]
        return { faultId = faultId, isCritical = isCritical, system = definition ~= nil and definition.system or nil }
    end
    if code.cylinders ~= nil then
        local sum = 0
        for index = 1, #target:getUniqueId() do
            sum = sum + string.byte(target:getUniqueId(), index)
        end
        spn = spn + sum % code.cylinders
    end
    return { faultId = faultId, isCritical = isCritical, ecu = ecu, spn = spn,
        fmi = isCritical and code.critical or code.warning }
end

---Returns the controllers of a machine, in scan order
-- @param table target machine
-- @return table controllers controllers
function RMS_DiagnosticTool.getControllers(target)
    local present = { DASHBOARD = true }
    for faultId, code in pairs(RMS_Config.DIAGNOSTIC.FAULT_CODES) do
        local definition = RMS_Breakdowns.DEFINITIONS[faultId]
        if definition ~= nil and definition.fitsMachine(target) then
            for _, wayCode in pairs(code.branches or {}) do
                local wayEcu = getCodeController(target, wayCode, faultId)
                if wayEcu ~= nil then
                    present[wayEcu] = true
                end
            end
            local ecu = code.spn ~= nil and getCodeController(target, code, faultId) or nil
            if ecu ~= nil then
                present[ecu] = true
            end
        end
    end
    -- a controller answers the scan with the codes it keeps
    for _, entry in ipairs(RMS_FaultMemory.getEntries(target)) do
        present[entry.ecu] = true
    end
    local controllers = {}
    for _, ecu in ipairs(RMS_Config.DIAGNOSTIC.ECUS) do
        if present[ecu] then
            table.insert(controllers, ecu)
        end
    end
    return controllers
end

---Returns the level a float switch reads, nil without the switch
-- @param boolean isFitted true when the machine carries the switch
-- @param function getIsLow tells whether the level is low
-- @param table vehicle machine
-- @return boolean? isLow true under the switch, nil without it
local function readLevelSwitch(isFitted, getIsLow, vehicle)
    if not isFitted then
        return nil
    end
    return getIsLow(vehicle)
end

---Tells whether a fault of a machine has come out, a dormant one doing nothing yet
-- @param table target machine
-- @param string faultId breakdown
-- @return boolean isActive true once it acts
local function getIsFaultActive(target, faultId)
    local breakdown = target:getMachineFaults()[faultId]
    return breakdown ~= nil and breakdown.isActive
end

---Returns the fuel supply pressure the engine controller reads, nil without the supply pump
-- @param table vehicle machine
-- @return float? pressure pressure (kPa)
function RMS_DiagnosticTool.getFuelSupplyPressure(vehicle)
    local definition = RMS_Breakdowns.DEFINITIONS.FUEL_PUMP_WEAR
    if not definition.fitsMachine(vehicle) then
        return nil
    end
    local C = RMS_Config.DIAGNOSTIC.ACTUATION
    local pressure, lowPressure
    if vehicle:getIsMotorStarted() then
        pressure, lowPressure = C.FUEL_RUNNING_PRESSURE, C.FUEL_RUNNING_LOW_PRESSURE
    elseif RMS_DiagnosticTool.getActuatedState(vehicle, "FUEL_FEED_PUMP") then
        pressure, lowPressure = C.FUEL_PRIMING_PRESSURE, C.FUEL_PRIMING_PRESSURE
    else
        return 0
    end
    if getIsFaultActive(vehicle, "FUEL_PUMP_WEAR") then
        -- a worn pump stays under the healthy figure, lower at each stage
        return lowPressure * (1 - vehicle:getMachineFaults().FUEL_PUMP_WEAR.stage / (#definition.stages + 1))
    end
    return pressure
end

---Returns the AdBlue pressure the engine controller reads, nil without AdBlue
-- @param table vehicle machine
-- @return float? pressure pressure (kPa)
function RMS_DiagnosticTool.getAdBluePressure(vehicle)
    if not RMS_Breakdowns.DEFINITIONS.ADBLUE_PUMP_FAILURE.fitsMachine(vehicle) then
        return nil
    end
    local isPumping = vehicle:getIsMotorStarted() or RMS_DiagnosticTool.getActuatedState(vehicle, "ADBLUE_PUMP") == true
    local hasFluid = (RMS_AdBlue.getLevel(vehicle) or 0) > 0
    return isPumping and hasFluid and not getIsFaultActive(vehicle, "ADBLUE_PUMP_FAILURE") and RMS_Config.DIAGNOSTIC.ACTUATION.ADBLUE_PRESSURE or 0
end

---Returns the fan speed the engine controller reads, nil without a fan it drives
-- @param table vehicle machine
-- @return float? rpm fan speed (rpm)
function RMS_DiagnosticTool.getFanSpeed(vehicle)
    if RMS_Utils.getFanDrive(vehicle) ~= "ELECTRONIC" then
        return nil
    end
    return RMS_DiagnosticTool.getEngineSpeed(vehicle) * vehicle.spec_RealisticMechanicalSystems.fanClutchShare
end

---Measurements the controllers read live, in the order of the page; one with a code takes its controller and name from it
local MEASUREMENTS = {
    { ecu = "ENGINE", label = "rms_diagnostic_freeze_engine_speed", unit = "rpm",
        read = function(vehicle) return RMS_DiagnosticTool.getEngineSpeed(vehicle) end },
    { ecu = "ENGINE", label = "rms_diagnostic_freeze_engine_load", unit = "percent",
        read = function(vehicle) return RMS_DiagnosticTool.getEngineLoad(vehicle) * 100 end },
    { code = "COOLANT_TEMPERATURE", unit = "temperature", read = function(_, spec) return spec.coolantTemp end },
    { code = "COOLANT_LEVEL", unit = "level", read = function(vehicle)
        return readLevelSwitch(RealisticMechanicalSystems.getIsTelltaleFitted(vehicle, "coolantLevel"),
            RealisticMechanicalSystems.getIsCoolantLevelLow, vehicle)
    end },
    { code = "OIL_PRESSURE", unit = "pressure", read = function(vehicle) return RMS_DiagnosticTool.getOilPressure(vehicle) end },
    { code = "FUEL_PUMP_WEAR", unit = "pressure", read = function(vehicle) return RMS_DiagnosticTool.getFuelSupplyPressure(vehicle) end },
    { code = "FAN_CLUTCH_WEAR", unit = "rpm", read = function(vehicle) return RMS_DiagnosticTool.getFanSpeed(vehicle) end },
    { ecu = "ENGINE", label = "rms_diagnostic_adblue_pressure", unit = "pressure",
        read = function(vehicle) return RMS_DiagnosticTool.getAdBluePressure(vehicle) end },
    { code = "ADBLUE_TANK_LEVEL", unit = "percent", read = function(vehicle)
        local level = RMS_AdBlue.getLevel(vehicle)
        return level ~= nil and level * 100 or nil
    end },
    { code = "PARTICULATE_FILTER_SOOT_OVERLOAD", unit = "percent", read = function(_, spec)
        return spec.hasParticulateFilter and spec.fuelReading.particulateFilterLevel * 100 or nil
    end },
    { ecu = "ENGINE", label = "rms_diagnostic_freeze_service_hours", unit = "hours",
        read = function(vehicle) return RMS_Utils.getHourMeter(vehicle) end },
    { code = "TRANSMISSION_OIL_TEMPERATURE", unit = "temperature", read = function(_, spec) return spec.gearboxOilTemp end },
    { code = "HYDRAULIC_OIL_TEMPERATURE", unit = "temperature", read = function(_, spec) return spec.hydraulicTemperature end },
    { code = "HYDRAULIC_OIL_LEVEL", unit = "level", read = function(vehicle, spec)
        return readLevelSwitch(spec.systems.hydraulics.enabled, RealisticMechanicalSystems.getIsHydraulicOilLow, vehicle)
    end },
    { code = "ELECTRIC_MOTOR_BEARING_WEAR", unit = "temperature", read = function(_, spec) return spec.coolantTemp end },
    { code = "TRACTION_BATTERY_TEMPERATURE", unit = "temperature", read = function(_, spec) return spec.tractionBatteryTempC end },
    { ecu = "TRACTION_BATTERY", label = "rms_diagnostic_traction_battery_charge", unit = "percent", read = function(vehicle)
        local fillUnitIndex = vehicle:getConsumerFillUnitIndex(FillType.ELECTRICCHARGE)
        return fillUnitIndex ~= nil and vehicle:getFillUnitFillLevelPercentage(fillUnitIndex) * 100 or nil
    end },
    { code = "LOW_VOLTAGE_IDLE", unit = "voltage", read = function(_, spec) return spec.circuitVoltage end },
    { ecu = "DASHBOARD", label = "rms_diagnostic_freeze_speed", unit = "speed", read = function(vehicle) return vehicle:getLastSpeed() end }
}

---Returns how many measurements a controller shows at most, the rows of the page
-- @return integer count measurements of the controller that has the most
function RMS_DiagnosticTool.getMaxMeasurements()
    local counts, most = {}, 0
    for _, measurement in ipairs(MEASUREMENTS) do
        local ecu = measurement.ecu or RMS_Config.DIAGNOSTIC.FAULT_CODES[measurement.code].ecu
        counts[ecu] = (counts[ecu] or 0) + 1
        most = math.max(most, counts[ecu])
    end
    return most
end

---Returns what a controller of a machine measures live, in the order of the page
-- @param table target machine
-- @param string ecu controller
-- @return table measurements name, unit and value of each measurement the machine has
function RMS_DiagnosticTool.getMeasurements(target, ecu)
    local spec = target.spec_RealisticMechanicalSystems
    local measurements = {}
    for _, measurement in ipairs(MEASUREMENTS) do
        local carried, name
        if measurement.code ~= nil then
            local spn
            carried, spn = getCodeController(target, RMS_Config.DIAGNOSTIC.FAULT_CODES[measurement.code], measurement.code)
            name = spn ~= nil and RMS_DiagnosticTool.getSpnName(spn) or nil
        else
            carried, name = getCarriedController(target, measurement), g_i18n:getText(measurement.label)
        end
        if carried == ecu then
            local value = measurement.read(target, spec)
            if value ~= nil then
                table.insert(measurements, { name = name, unit = measurement.unit, value = value })
            end
        end
    end
    return measurements
end

---What a troubleshooting has the player check: a circuit, a value frozen with the code and read live, one read live or something to do
local CHECKS = {
    crankcaseOil = { circuit = "crankcaseOil" },
    coolant = { circuit = "coolant", code = "COOLANT_LEVEL" },
    gearboxOil = { circuit = "gearboxOil" },
    hydraulicOil = { circuit = "hydraulicOil", code = "HYDRAULIC_OIL_LEVEL" },
    radiator = { label = "rms_footcheck_radiator", isBlownOut = true },
    airfilter = { label = "rms_footcheck_air_filter", isBlownOut = true },
    engineLoad = { label = "rms_diagnostic_freeze_engine_load", freeze = "load", unit = "percent" },
    engineSpeed = { label = "rms_diagnostic_freeze_engine_speed", freeze = "rpm", unit = "rpm", isFuelled = true },
    coolantTemp = { label = "rms_diagnostic_spn_110", freeze = "coolant", unit = "temperature", code = "COOLANT_TEMPERATURE" },
    voltage = { label = "rms_diagnostic_spn_168", code = "LOW_VOLTAGE_IDLE" },
    adBlue = { label = "rms_diagnostic_spn_1761", code = "ADBLUE_TANK_LEVEL" },
    lights = { label = "rms_diagnostic_troubleshooting_lights", action = "rms_diagnostic_troubleshooting_switch_off" },
    charging = { label = "rms_diagnostic_troubleshooting_charging", action = "rms_diagnostic_troubleshooting_cool_down" }
}

---Returns what the controllers of a machine read live for a point to check, under its code or, without one, under its name
-- @param table target machine
-- @param table check point to check
-- @return any value value, nil when they do not read it
-- @return string? unit unit of the value
local function readMeasurement(target, check)
    if not RMS_DiagnosticTool.getIsPowered(target) then
        return nil
    end
    for _, measurement in ipairs(MEASUREMENTS) do
        local isRead
        if check.code ~= nil then
            isRead = measurement.code == check.code
                and getCodeController(target, RMS_Config.DIAGNOSTIC.FAULT_CODES[check.code], check.code) ~= nil
        else
            isRead = measurement.code == nil and measurement.label == check.label and getCarriedController(target, measurement) ~= nil
        end
        if isRead then
            return measurement.read(target, target.spec_RealisticMechanicalSystems), measurement.unit
        end
    end
    return nil
end

---Returns the line of a point to check
-- @param table target machine
-- @param table check point to check
-- @param table? freeze frozen data of the code
-- @param boolean isLive true to read live a value a code freezes
-- @return table? row label and value, or what to do, nil when the machine has no such point
local function getCheckRow(target, check, freeze, isLive)
    local spec = target.spec_RealisticMechanicalSystems
    if check.isBlownOut and not spec.blowOutApplies or check.isFuelled and spec.isElectricMachine
        or check.circuit ~= nil and RMS_Fluids.getCapacity(target, check.circuit) <= 0 then
        return nil
    end
    local row = { label = check.label or RMS_Fluids.getCircuitTextKey(target, check.circuit),
        action = check.action or "rms_footcheck_dialog_title" }
    if check.freeze ~= nil and not isLive then
        row.value, row.unit, row.isFrozen = freeze ~= nil and freeze[check.freeze] or nil, check.unit, true
    elseif check.code ~= nil or check.freeze ~= nil then
        row.value, row.unit = readMeasurement(target, check)
    end
    if row.value == nil and (check.freeze ~= nil or check.code ~= nil and check.circuit == nil) then
        return nil
    end
    return row
end

---Tells whether a fault of a part is found and gives what its guide looks for
-- @param table target machine
-- @param table part breakdown of the part, its way when the guide names one, the effects its stage must carry
-- @param boolean mustAct true when the fault must act, a quick fix suspending it
-- @return boolean isFound true when it is
local function getIsPartFound(target, part, mustAct)
    local breakdown = target:getMachineFaults()[part[1]]
    if breakdown == nil or not breakdown.isVisible or mustAct and not breakdown.isActive
        or part.branch ~= nil and breakdown.branch ~= part.branch then
        return false
    end
    if part.effects == nil then
        return true
    end
    local stage = RMS_Breakdowns.DEFINITIONS[part[1]].stages[breakdown.stage]
    for _, effect in ipairs(RMS_Utils.getBranchItems(stage.effects, breakdown)) do
        if part.effects[effect.id] then
            return true
        end
    end
    return false
end

---Adds the part of a breakdown to inspect, once
-- @param table target machine
-- @param table rows lines of the parts, filled
-- @param string faultId breakdown
-- @param boolean isFound true when its fault is found
local function addPartRow(target, rows, faultId, isFound)
    local definition = RMS_Breakdowns.DEFINITIONS[faultId]
    if not definition.fitsMachine(target) then
        return
    end
    local label = RMS_Utils.getBreakdownPartKey(target, definition)
    for _, row in ipairs(rows) do
        if row.label == label then
            row.isFound = row.isFound or isFound
            return
        end
    end
    table.insert(rows, { label = label, isFound = isFound, needsTool = RealisticMechanicalSystems.getBreakdownNeedsDiagnosticTool(faultId) })
end

---Tells whether a breakdown can report a code on a machine, in any of its ways
-- @param table target machine
-- @param string faultId breakdown
-- @param table code fault code of the breakdown, or of one of its ways
-- @param table entry fault entry of the code
-- @return boolean reportsCode true when it can
local function getReportsCode(target, faultId, code, entry)
    for _, wayCode in pairs(code.branches or {}) do
        if getReportsCode(target, faultId, wayCode, entry) then
            return true
        end
    end
    if code.spn == nil then
        return false
    end
    local ecu, spn, variantCode = getCodeController(target, code, faultId)
    return ecu == entry.ecu and entry.spn >= spn and entry.spn < spn + (variantCode.cylinders or 1)
        and (entry.fmi == variantCode.warning or entry.fmi == variantCode.critical)
end

---Tells whether the part of a breakdown is quicker to repair than another's, by name between equals
-- @param string a breakdown
-- @param string b other breakdown
-- @return boolean isQuicker true when a comes first
local function getIsQuickerToRepair(a, b)
    local operations = RMS_Config.SERVICES.REPAIR_OPERATIONS
    local hoursA, hoursB = operations[a].hours, operations[b].hours
    return hoursA < hoursB or hoursA == hoursB and a < b
end

---Returns the parts of the breakdowns that can report a code on a machine, the quickest to repair first
-- @param table target machine
-- @param table entry fault entry of the code
-- @return table parts breakdown of each part
local function getReportingParts(target, entry)
    local listedFaults = {}
    for faultId, code in pairs(RMS_Config.DIAGNOSTIC.FAULT_CODES) do
        if RMS_Breakdowns.DEFINITIONS[faultId] ~= nil and getReportsCode(target, faultId, code, entry) then
            table.insert(listedFaults, faultId)
        end
    end
    table.sort(listedFaults, getIsQuickerToRepair)
    local parts = {}
    for index, faultId in ipairs(listedFaults) do
        parts[index] = { faultId }
    end
    return parts
end

---Returns the parts a guide names, in its order: its own, those of a common sump, those of the cooling
-- @param table target machine
-- @param table guide guide of a code
-- @return table parts breakdown of each part, with the way the guide names
local function getGuideParts(target, guide)
    local C = RMS_Config.DIAGNOSTIC
    local coolingParts = guide.hasCoolingParts and C.COOLING_PARTS or {}
    local commonSumpParts = target.spec_RealisticMechanicalSystems.hasCommonSump and guide.commonSumpParts or {}
    local groups = guide.isCoolingFirst and { coolingParts, guide.parts } or { guide.parts, commonSumpParts, coolingParts }
    local parts = {}
    for _, group in ipairs(groups) do
        for _, part in ipairs(group) do
            table.insert(parts, type(part) == "table" and part or { part })
        end
    end
    return parts
end

---Returns the lines of a troubleshooting: the points to check, the components the PC tests, the parts to inspect
-- @param table target machine
-- @param table checkNames points to check
-- @param table parts breakdown of each part, in order
-- @param table? freeze frozen data of the code, nil for a symptom
-- @param boolean isSymptom true for a symptom: values read live and faults found only while they act
-- @return table? troubleshooting lines of the checks, the tests and the parts, nil when there is nothing to look for
local function getTroubleshootingLines(target, checkNames, parts, freeze, isSymptom)
    local checks, tests, inspected = {}, {}, {}
    for _, name in ipairs(checkNames) do
        local row = getCheckRow(target, CHECKS[name], freeze, isSymptom)
        if row ~= nil then
            table.insert(checks, row)
        end
    end
    local isTested = {}
    for _, actuation in ipairs(RMS_DiagnosticTool.getActuations(target)) do
        isTested[actuation.definition.faultId] = true
    end
    for _, part in ipairs(parts) do
        addPartRow(target, isTested[part[1]] and tests or inspected, part[1], getIsPartFound(target, part, isSymptom))
    end
    if #checks + #tests + #inspected == 0 then
        return nil
    end
    return { checks = checks, tests = tests, parts = inspected }
end

---Returns how to look for the cause of a code: what the player checks, the components the PC tests, then the parts to inspect
-- @param table target machine
-- @param table entry fault entry of the code
-- @return table? troubleshooting lines of the checks, the tests and the parts, nil when there is nothing to look for
function RMS_DiagnosticTool.getTroubleshooting(target, entry)
    if entry.spn == nil or entry.faultId == RMS_AdBlue.FAULT_ID
        or RealisticMechanicalSystems.getBreakdownNeedsDiagnosticTool(entry.faultId) then
        return nil
    end
    local guide = RMS_Config.DIAGNOSTIC.TROUBLESHOOTING[entry.spn]
    if guide ~= nil then
        return getTroubleshootingLines(target, guide.checks, getGuideParts(target, guide), entry.freeze, false)
    end
    return getTroubleshootingLines(target, {}, getReportingParts(target, entry), entry.freeze, false)
end

local effectCarriers
local symptomParts = {}

---Returns the breakdowns of parts that carry each effect, in a stage or worn
-- @return table carriers breakdowns by effect
local function getEffectCarriers()
    if effectCarriers == nil then
        effectCarriers = {}
        ---Adds a breakdown carrying an effect
        -- @param string effectKey effect
        -- @param string faultId breakdown
        local function addCarrier(effectKey, faultId)
            effectCarriers[effectKey] = effectCarriers[effectKey] or {}
            effectCarriers[effectKey][faultId] = true
        end

        for faultId, definition in pairs(RMS_Breakdowns.DEFINITIONS) do
            if definition.isPartFault then
                for _, stage in ipairs(definition.stages) do
                    for _, effect in ipairs(stage.effects) do
                        addCarrier(effect.id, faultId)
                    end
                end
            end
        end
        for _, symptom in ipairs(RMS_Config.MACHINE.WORN_PART_SYMPTOMS) do
            for _, carriers in ipairs({ symptom.combustion or {}, symptom.electric or {} }) do
                for _, faultId in ipairs(carriers) do
                    addCarrier(symptom.effect, faultId)
                end
            end
        end
    end
    return effectCarriers
end

---Returns the parts that give a symptom: those carrying one of its effects in its systems, and those it names, the quickest to repair first
-- @param table symptom symptom
-- @return table parts breakdown of each part, with the effects its stage must carry or the way the symptom names
local function getSymptomParts(symptom)
    if symptomParts[symptom] == nil then
        local systems, effects, carriedEffects = {}, {}, {}
        for _, system in ipairs(symptom.systems) do
            systems[RealisticMechanicalSystems.SYSTEMS[system]] = true
        end
        for _, effectKey in ipairs(symptom.effects) do
            effects[effectKey] = true
        end
        -- a listed effect may give the symptom, the PC not knowing whether it does: its part is listed, never marked found
        for _, groupedEffects in ipairs({ symptom.effects, symptom.listedEffects or {} }) do
            for _, effectKey in ipairs(groupedEffects) do
                for faultId in pairs(getEffectCarriers()[effectKey] or {}) do
                    if systems[RMS_Breakdowns.DEFINITIONS[faultId].system] then
                        carriedEffects[faultId] = carriedEffects[faultId] or (effects[effectKey] and effects or {})
                    end
                end
            end
        end
        local parts = {}
        for faultId, partEffects in pairs(carriedEffects) do
            table.insert(parts, { faultId, effects = partEffects })
        end
        for _, part in ipairs(symptom.parts or {}) do
            table.insert(parts, part)
        end
        table.sort(parts, function(a, b) return getIsQuickerToRepair(a[1], b[1]) end)
        symptomParts[symptom] = parts
    end
    return symptomParts[symptom]
end

---Returns how to look for the cause of a symptom: what the player checks, the components the PC tests, then the parts to inspect
-- @param table target machine
-- @param table symptom symptom
-- @return table? troubleshooting lines of the checks, the tests and the parts, nil when the machine has nothing that gives it
function RMS_DiagnosticTool.getSymptomTroubleshooting(target, symptom)
    if symptom.guide ~= nil then
        local guide = RMS_Config.DIAGNOSTIC.TROUBLESHOOTING[symptom.guide]
        local effects = {}
        for _, effectKey in ipairs(symptom.effects) do
            effects[effectKey] = true
        end
        local parts = {}
        for index, part in ipairs(getGuideParts(target, guide)) do
            parts[index] = { part[1], branch = part.branch, effects = effects }
        end
        table.sort(parts, function(a, b) return getIsQuickerToRepair(a[1], b[1]) end)
        return getTroubleshootingLines(target, guide.checks, parts, nil, true)
    end
    return getTroubleshootingLines(target, symptom.checks, getSymptomParts(symptom), nil, true)
end

---Returns the symptoms the PC guides on a fuelled machine, each under the first of its controllers the machine carries, in the order of the page
-- @param table target machine
-- @return table symptoms definition and controller of each symptom, none on an electric machine
function RMS_DiagnosticTool.getSymptoms(target)
    if target.spec_RealisticMechanicalSystems.isElectricMachine then
        return {}
    end
    local isCarried = {}
    for _, ecu in ipairs(RMS_DiagnosticTool.getControllers(target)) do
        isCarried[ecu] = true
    end
    local symptoms = {}
    for _, definition in ipairs(RMS_Config.DIAGNOSTIC.SYMPTOMS) do
        for _, ecu in ipairs(definition.ecus) do
            if isCarried[ecu] then
                local troubleshooting = RMS_DiagnosticTool.getSymptomTroubleshooting(target, definition)
                if troubleshooting ~= nil and #troubleshooting.tests + #troubleshooting.parts > 0 then
                    table.insert(symptoms, { definition = definition, ecu = ecu })
                end
                break
            end
        end
    end
    return symptoms
end

---Returns how many lines the troubleshooting of a code shows at most, the titles of its three steps included
-- @return integer count lines
function RMS_DiagnosticTool.getMaxTroubleshootingRows()
    local C = RMS_Config.DIAGNOSTIC
    local most = 0
    for _, guide in pairs(C.TROUBLESHOOTING) do
        most = math.max(most, #guide.checks + #guide.parts + #(guide.commonSumpParts or {}) + (guide.hasCoolingParts and #C.COOLING_PARTS or 0))
    end
    return most + 3
end

---Adds the codes the controllers set from measured values
-- @param table target machine
-- @param table codes fault entries, filled
-- @param table stored fault entries by code, filled
local function addMeasuredCodes(target, codes, stored)
    local spec = target.spec_RealisticMechanicalSystems
    local protection = target:getMachineFaults().ENGINE_THERMAL_PROTECTION
    local protectionStage = protection ~= nil and protection.stage or 0
    local readings = {}
    -- the code holds while the controller derates
    if spec.coolantTemp >= RMS_Config.THERMAL.ENGINE_PROTECTION.SEVERE_TEMP or protectionStage == 2 then
        readings.COOLANT_TEMPERATURE_SEVERE = true
    elseif protectionStage == 1 then
        readings.COOLANT_TEMPERATURE = true
    else
        local state = RMS_Thermal.getCoolantTelltaleState(spec)
        if state ~= nil then
            readings.COOLANT_TEMPERATURE = state == "CRITICAL"
        end
    end
    if RealisticMechanicalSystems.getIsCoolantLevelLow(target) then
        readings.COOLANT_LEVEL = false
    end
    if spec.oilPressureAlert > 0 then
        readings.OIL_PRESSURE = spec.oilPressureAlert == 2
    end
    if RealisticMechanicalSystems.getIsGearboxOilHot(target) then
        readings.TRANSMISSION_OIL_TEMPERATURE = false
    end
    if RealisticMechanicalSystems.getIsHydraulicOilHot(target) then
        readings.HYDRAULIC_OIL_TEMPERATURE = false
    end
    if RealisticMechanicalSystems.getIsHydraulicOilLow(target) then
        readings.HYDRAULIC_OIL_LEVEL = false
    end
    if spec.isElectricMachine then
        local hot = RMS_Config.ELECTRIC_DRIVE.BATTERY_HOT
        -- each level crossed keeps its code, the severe one while the battery stays cut
        if spec.tractionBatteryTempC > hot.WARNING then
            readings.TRACTION_BATTERY_TEMPERATURE = false
        end
        if spec.tractionBatteryTempC > hot.START then
            readings.TRACTION_BATTERY_TEMPERATURE_LIMIT = false
        end
        if spec.isTractionBatteryCut then
            readings.TRACTION_BATTERY_TEMPERATURE_SEVERE = true
        end
        if spec.coolantTemp > RMS_Config.ELECTRIC_DRIVE.THERMAL.TELLTALE.WARNING then
            readings.DRIVE_OVERHEAT = RMS_ElectricDrive.getHotDriveShare(spec) == 0
        end
    end
    if spec.chargeWarning > 0 then
        readings[spec.isElectricMachine and "DCDC_CONVERTER_FAILURE" or "CHARGING_OUTPUT"] = spec.chargeWarning == 2
    end
    if spec.voltageWarning == 2 then
        readings.LOW_VOLTAGE_HIGH_RPM = false
    elseif spec.voltageWarning == 1 then
        readings.LOW_VOLTAGE_IDLE = false
    end
    for faultId, isCritical in pairs(readings) do
        local entry = RMS_DiagnosticTool.getFaultEntry(target, faultId, isCritical)
        if entry.spn ~= nil then
            local key = string.format("%s %d %d", entry.ecu, entry.spn, entry.fmi)
            if stored[key] == nil then
                stored[key] = entry
                table.insert(codes, entry)
            end
        end
    end
end

---Returns the codes the controllers of a machine hold, nil without power unless a workshop switches it on
-- @param table target machine
-- @param boolean? isWorkshop true for a workshop, which switches the current on
-- @return table? codes fault entries, nil without power
-- @return string? reason "power", "current" or "battery" without power
function RMS_DiagnosticTool.readFaultCodes(target, isWorkshop)
    local fault = not isWorkshop and RMS_DiagnosticTool.getPowerFault(target) or nil
    if fault ~= nil then
        return nil, fault
    end
    local registry = RMS_Breakdowns.DEFINITIONS
    local critical = RMS_Breakdowns.COLORS.CRITICAL
    local seen = target.spec_RealisticMechanicalSystems.seenBreakdowns
    local codes, stored = {}, {}
    addMeasuredCodes(target, codes, stored)
    for faultId, breakdown in pairs(target:getMachineFaults()) do
        local definition = registry[faultId]
        local stage = breakdown.isActive and definition.stages[breakdown.stage] or nil
        local indicators = stage ~= nil and RMS_Utils.getBranchItems(stage.indicators, breakdown) or {}
        -- a controller holds the code of what it sees
        if #indicators > 0 and definition.system ~= nil and (definition.seenBy == nil or seen[faultId]) then
            local isCritical = false
            for _, indicator in ipairs(indicators) do
                isCritical = isCritical or indicator.color == critical
            end
            local entry = RMS_DiagnosticTool.getFaultEntry(target, faultId, isCritical)
            local key = entry.spn ~= nil and string.format("%s %d %d", entry.ecu, entry.spn, entry.fmi) or entry.system
            if stored[key] == nil then
                stored[key] = entry
                table.insert(codes, entry)
            else
                stored[key].isCritical = stored[key].isCritical or entry.isCritical
            end
        end
    end
    RMS_AdBlue.addFaultCode(target, codes, stored)
    table.sort(codes, function(a, b)
        if (a.spn ~= nil) ~= (b.spn ~= nil) then
            return a.spn ~= nil
        end
        return (a.spn or 0) < (b.spn or 0) or a.spn == b.spn and a.faultId < b.faultId
    end)
    return codes
end

---Returns the codes of a logged reading or clearing in the PC's format
-- @param table vehicle vehicle
-- @param table entry log entry of the reading
-- @return table codes texts of the codes
function RMS_DiagnosticTool.getReadingCodes(vehicle, entry)
    local codes, written = {}, {}
    for reading in string.gmatch(entry.firstChoice, "[^,]+") do
        local code
        local spn, fmi, state = reading:match("^[%u_]+:(%d+):(%d+):([AI]):%d+$")
        if spn ~= nil then
            code = string.format("SPN %d FMI %d", spn, fmi)
            if state == "I" then
                code = string.format(g_i18n:getText("rms_diagnostic_log_inactive"), code)
            end
        else
            local faultId, critical = reading:match("^([%w_]+):([01])$")
            if faultId ~= nil then
                local fault = RMS_DiagnosticTool.getFaultEntry(vehicle, faultId, critical == "1")
                code = fault.spn ~= nil and string.format("SPN %d FMI %d", fault.spn, fault.fmi)
                    or g_i18n:getText("rms_diagnostic_uncoded_title")
            end
        end
        if code ~= nil and not written[code] then
            written[code] = true
            table.insert(codes, code)
        end
    end
    return codes
end

---Returns the codes of a reading in one line, or that it found none
-- @param table vehicle vehicle
-- @param table entry log entry of the reading
-- @return string text codes
function RMS_DiagnosticTool.formatReadingCodes(vehicle, entry)
    local codes = RMS_DiagnosticTool.getReadingCodes(vehicle, entry)
    return #codes > 0 and table.concat(codes, ", ") or g_i18n:getText("rms_diagnostic_no_fault")
end

---Starts a scan of the plugged machine, or returns why not
-- @param table tool trolley
-- @param boolean? isIfNeeded true to keep a scan that runs or has finished
-- @return string result "ok" or an error code
function RMS_DiagnosticTool.startScan(tool, isIfNeeded)
    local spec = tool[RMS_DiagnosticTool.SPEC_TABLE_NAME]
    if spec.target == nil then
        return "unplugged"
    end
    if isIfNeeded and (spec.scanState == RMS_DiagnosticTool.SCAN.RUNNING or spec.scanState == RMS_DiagnosticTool.SCAN.DONE) then
        return "ok"
    end
    local codes, fault = RMS_DiagnosticTool.readFaultCodes(spec.target)
    if codes == nil then
        return fault
    end
    RMS_FaultMemory.update(spec.target)
    spec.scanState = RMS_DiagnosticTool.SCAN.RUNNING
    spec.scanStartTime = g_currentMission.time
    spec.scanFaults = {}
    -- numbered codes are read from the controllers' memory
    for _, entry in ipairs(codes) do
        if entry.spn == nil then
            table.insert(spec.scanFaults, entry)
        end
    end
    -- the scan shows the memory as it read it: a code stored after it waits for the next scan
    spec.scanCodes = {}
    for _, entry in ipairs(RMS_FaultMemory.getEntries(spec.target)) do
        table.insert(spec.scanCodes, { ecu = entry.ecu, spn = entry.spn, fmi = entry.fmi, isActive = entry.isActive, count = entry.count })
    end
    tool:raiseDirtyFlags(spec.dirtyFlag)
    tool:raiseActive()
    return "ok"
end

---Takes out of the scan of the PC plugged into a machine the codes cleared from its memory, on the server:
-- a fault coming back stores a new code, which waits for the next scan
-- @param table target machine whose memory was cleared
function RMS_DiagnosticTool.forgetClearedCodes(target)
    local tool = RMS_DiagnosticTool.getConnectedTool(target)
    if tool == nil then
        return
    end
    local spec = tool[RMS_DiagnosticTool.SPEC_TABLE_NAME]
    local stored = {}
    for _, entry in ipairs(RMS_FaultMemory.getEntries(target)) do
        stored[string.format("%s %d %d", entry.ecu, entry.spn, entry.fmi)] = true
    end
    local kept = {}
    for _, code in ipairs(spec.scanCodes) do
        if stored[string.format("%s %d %d", code.ecu, code.spn, code.fmi)] then
            table.insert(kept, code)
        end
    end
    if #kept ~= #spec.scanCodes then
        spec.scanCodes = kept
        tool:raiseDirtyFlags(spec.dirtyFlag)
    end
end

---Has the controllers of the plugged machine answer the fault code reading with what they read now, even with the engine off, on the server
-- @param table tool trolley
-- @param string ecu controller read, whose located faults are found
-- @return string result "ok" or "unplugged"
function RMS_DiagnosticTool.readMemory(tool, ecu)
    local target = tool[RMS_DiagnosticTool.SPEC_TABLE_NAME].target
    if target == nil then
        return "unplugged"
    end
    RMS_FaultMemory.update(target)
    if RMS_DiagnosticTool.getIsPowered(target) and RMS_DiagnosticTool.getIsLicenceValid(tool) then
        local readCodes = {}
        for _, entry in ipairs(RMS_FaultMemory.getEntries(target)) do
            if entry.ecu == ecu then
                table.insert(readCodes, entry)
            end
        end
        markLocatedFaultsFound(target, readCodes)
    end
    return "ok"
end

---Clears the inactive codes of a controller of the plugged machine, or of all, on the server
-- @param table tool trolley
-- @param string? ecu controller, nil for all
-- @return string result "cleared", "empty" when no code is left in memory, or an error code
function RMS_DiagnosticTool.clearCodes(tool, ecu)
    local target = tool[RMS_DiagnosticTool.SPEC_TABLE_NAME].target
    if target == nil then
        return "unplugged"
    end
    local fault = RMS_DiagnosticTool.getPowerFault(target)
    if fault ~= nil then
        return fault
    end
    -- the controllers answer the PC with what they read now, even with the engine off
    RMS_FaultMemory.update(target)
    local cleared = {}
    for _, entry in ipairs(RMS_FaultMemory.getEntries(target)) do
        if not entry.isActive and (ecu == nil or entry.ecu == ecu) then
            table.insert(cleared, entry)
        end
    end
    RMS_FaultMemory.clearInactive(target, ecu)
    if #cleared > 0 then
        addDiagnosticToLog(target, RealisticMechanicalSystems.LOG_DIAGNOSTIC_CLEAR, getStoredReadings(cleared))
    end
    for _, entry in ipairs(RMS_FaultMemory.getEntries(target)) do
        if ecu == nil or entry.ecu == ecu then
            return "cleared"
        end
    end
    return "empty"
end

---Returns where the particulate filter of a machine stands for a regeneration at the PC, on the server and on a client
-- @param table target machine
-- @return string state "running", "blocked", "ready" when saturated, "automatic" when called or under way, or "not_needed"
function RMS_DiagnosticTool.getRegenerationState(target)
    local spec = target.spec_RealisticMechanicalSystems
    local level = spec.fuelReading.particulateFilterLevel
    if spec.fuelReading.isForcedRegeneration then
        return "running"
    elseif spec.faultEffects.PARTICULATE_FILTER_BLOCKED ~= nil then
        return "blocked"
    elseif level >= RMS_Config.EXHAUST.PARTICULATE_FILTER.SERVICE_LEVEL then
        return "ready"
    elseif level >= 1 or spec.fuelReading.isParticulateFilterRegenerating then
        return "automatic"
    end
    return "not_needed"
end

---Tells whether a machine shifts through gears, the only transmission the game knows a neutral for
-- @param table target machine
-- @return boolean hasGearbox true with gears
function RMS_DiagnosticTool.getHasGearbox(target)
    local motor = target:getMotor()
    return motor.forwardGears ~= nil or motor.backwardGears ~= nil
end

---Returns which conditions of a regeneration started by the PC a machine does not meet
-- @param table target machine plugged into
-- @return table blockers engine, cold, gear and moving, each true when it keeps the regeneration from starting
function RMS_DiagnosticTool.getRegenerationBlockers(target)
    return {
        engine = target:getMotorState() ~= MotorState.ON,
        cold = target.spec_RealisticMechanicalSystems.rawCoolantTemp <= RMS_Config.EXHAUST.PARTICULATE_FILTER.FORCED_REGENERATION_COOLANT,
        gear = RMS_DiagnosticTool.getHasGearbox(target) and not target:getMotor():getIsInNeutral(),
        moving = math.abs(target:getLastSpeed()) > RMS_BatteryCharger.STOPPED_SPEED
    }
end

---Starts the regeneration of a saturated particulate filter of the plugged machine, or returns why not, on the server
-- @param table tool trolley
-- @return string result "ok" or an error code
function RMS_DiagnosticTool.startRegeneration(tool)
    local target = tool[RMS_DiagnosticTool.SPEC_TABLE_NAME].target
    if target == nil then
        return "unplugged"
    end
    local fault = RMS_DiagnosticTool.getPowerFault(target)
    if fault ~= nil then
        return fault
    end
    local state = RMS_DiagnosticTool.getRegenerationState(target)
    if state ~= "ready" then
        return state == "running" and "ok" or "regeneration_" .. state
    end
    local blockers = RMS_DiagnosticTool.getRegenerationBlockers(target)
    if blockers.engine then
        return "regeneration_engine"
    elseif blockers.cold then
        return "regeneration_cold"
    elseif blockers.gear then
        return "regeneration_gear"
    elseif blockers.moving then
        return "moving"
    end
    target.spec_RealisticMechanicalSystems.fuelReading.isForcedRegeneration = true
    return "ok"
end

---
function RMS_DiagnosticTool.getRequiresPower(vehicle, superFunc)
    if vehicle:getMotorState() ~= MotorState.ON or RMS_DiagnosticTool.getConnectedTool(vehicle) == nil then
        return superFunc(vehicle)
    end
    local state = RMS_DiagnosticTool.getRegenerationState(vehicle)
    return state == "ready" or state == "running" or superFunc(vehicle)
end

---Stops the forced regeneration of the plugged machine, on the server
-- @param table tool trolley
-- @return string result "ok" or "unplugged"
function RMS_DiagnosticTool.stopRegeneration(tool)
    local target = tool[RMS_DiagnosticTool.SPEC_TABLE_NAME].target
    if target == nil then
        return "unplugged"
    end
    target.spec_RealisticMechanicalSystems.fuelReading.isForcedRegeneration = false
    return "ok"
end

---Components the PC switches on and off, in the order of the page; each one carried with the controller that codes its fault
local ACTUATIONS = {
    { id = "PREHEAT_RELAY", faultId = "PREHEAT_RELAY_FAILURE", isEngineOff = true, duration = "PREHEAT_MS" },
    { id = "FUEL_FEED_PUMP", faultId = "FUEL_PUMP_WEAR", isEngineOff = true, duration = "FUEL_PRIMING_MS" },
    { id = "ADBLUE_PUMP", faultId = "ADBLUE_PUMP_FAILURE" },
    { id = "FAN", faultId = "FAN_CLUTCH_WEAR", isEngineOn = true,
        isFitted = function(target) return RMS_Utils.getFanDrive(target) == "ELECTRONIC" end },
    { id = "FRONT_DRIVE", faultId = "FOUR_WD_CONTROL_FAILURE", revealedOffBranches = { [2] = true } }
}
RMS_DiagnosticTool.ACTUATIONS = ACTUATIONS

---Sets the test of a component a trolley holds, kept in the trolleys under test, on the server and on a client
-- @param table tool trolley
-- @param table? actuation test, nil for none
local function setActuation(tool, actuation)
    local spec = tool[RMS_DiagnosticTool.SPEC_TABLE_NAME]
    if spec.target ~= nil then
        RMS_Main.settleVehicle(spec.target)
    end
    spec.actuation = actuation
    actuatingTools[tool] = actuation ~= nil or nil
end

---Returns the components of a machine the PC switches on and off, in the order of the page
-- @param table target machine
-- @return table actuations definition and controller of each component
function RMS_DiagnosticTool.getActuations(target)
    local actuations = {}
    for index, definition in ipairs(ACTUATIONS) do
        local ecu = getCodeController(target, RMS_Config.DIAGNOSTIC.FAULT_CODES[definition.faultId], definition.faultId)
        if ecu ~= nil and RMS_Breakdowns.DEFINITIONS[definition.faultId].fitsMachine(target)
            and (definition.isFitted == nil or definition.isFitted(target)) then
            table.insert(actuations, { index = index, definition = definition, ecu = ecu })
        end
    end
    return actuations
end

---Returns whether the PC holds a component of a machine on, on the server and on a client
-- @param table target machine
-- @param string id component
-- @return boolean? isOn true when switched on, false when switched off, nil without a test of it
function RMS_DiagnosticTool.getActuatedState(target, id)
    for tool in pairs(actuatingTools) do
        local spec = tool[RMS_DiagnosticTool.SPEC_TABLE_NAME]
        if ACTUATIONS[spec.actuation.index].id == id and RMS_Utils.getConnectedObject(spec) == target then
            return spec.actuation.isOn
        end
    end
    return nil
end

---Tells whether a component answers the PC, its fault keeping it still
-- @param table target machine
-- @param table definition component
-- @return boolean answers true when it answers
function RMS_DiagnosticTool.getActuationAnswers(target, definition)
    return not getIsFaultActive(target, definition.faultId)
end

---Tells whether a component the PC switched on works, on the server and on a client
-- @param table target machine
-- @param string id component
-- @return boolean isWorking true while switched on and answering
function RMS_DiagnosticTool.getIsActuationWorking(target, id)
    if RMS_DiagnosticTool.getActuatedState(target, id) ~= true then
        return false
    end
    for _, definition in ipairs(ACTUATIONS) do
        if definition.id == id then
            return RMS_DiagnosticTool.getActuationAnswers(target, definition)
        end
    end
    return false
end

---Plays the click of a component the PC switches, for the players around the machine
-- @param table target machine
-- @param table definition component
local function playActuationClick(target, definition)
    local samples = target.spec_RealisticMechanicalSystems.samples
    local sample = definition.id == "PREHEAT_RELAY" and samples.preheatRelayOutside
        or definition.id == "FRONT_DRIVE" and samples.starterRelayClick or nil
    if sample ~= nil and RMS_DiagnosticTool.getActuationAnswers(target, definition) then
        RMS_SoundManager.playSample(sample)
    end
end

---Ends the test of a component, on the server
-- @param table tool trolley
function RMS_DiagnosticTool.endActuation(tool)
    local spec = tool[RMS_DiagnosticTool.SPEC_TABLE_NAME]
    if spec.actuation == nil then
        return
    end
    local wasOn = spec.actuation.isOn
    local definition = ACTUATIONS[spec.actuation.index]
    setActuation(tool, nil)
    if wasOn and spec.target ~= nil and tool.isClient then
        playActuationClick(spec.target, definition)
    end
    tool:raiseDirtyFlags(spec.dirtyFlag)
end

---Marks found the fault of a component that did not follow the command, on the server
-- @param table target machine
-- @param table definition component
-- @param boolean isOn true for the command that switches it on
local function revealActuatedFault(target, definition, isOn)
    local breakdown = target:getMachineFaults()[definition.faultId]
    if breakdown == nil or not breakdown.isActive or breakdown.isVisible then
        return
    end
    local isRevealedOff = definition.revealedOffBranches ~= nil and definition.revealedOffBranches[breakdown.branch or 1] == true
    if isOn ~= isRevealedOff then
        breakdown.isVisible = true
        RealisticMechanicalSystems.raiseRMSDirty(target, RealisticMechanicalSystems.SYNC_GROUP.BREAKDOWNS)
    end
end

---Returns why a component of the plugged machine may not be switched now, "ok" when it may
-- @param table target machine
-- @param table definition component
-- @return string result "ok" or an error code
local function validateActuation(target, definition)
    local fault = RMS_DiagnosticTool.getPowerFault(target)
    if fault ~= nil then
        return fault
    end
    if math.abs(target:getLastSpeed()) > RMS_BatteryCharger.STOPPED_SPEED then
        return "moving"
    end
    local isRunning = target:getMotorState() == MotorState.ON
    if definition.isEngineOff and target:getIsMotorStarted() then
        return "actuation_engine_running"
    end
    if definition.isEngineOn and not isRunning then
        return "actuation_engine_off"
    end
    return "ok"
end

---Switches a component of the plugged machine on or off, or returns why not, on the server
-- @param table tool trolley
-- @param string id component
-- @param boolean isOn true to switch it on
-- @return string result "ok" or an error code
function RMS_DiagnosticTool.actuate(tool, id, isOn)
    local spec = tool[RMS_DiagnosticTool.SPEC_TABLE_NAME]
    local target = spec.target
    if target == nil then
        return "unplugged"
    end
    local entry
    for _, actuation in ipairs(RMS_DiagnosticTool.getActuations(target)) do
        if actuation.definition.id == id then
            entry = actuation
        end
    end
    if entry == nil then
        return "unavailable"
    end
    local definition = entry.definition
    local result = validateActuation(target, definition)
    if result ~= "ok" then
        return result
    end
    if not isOn then
        -- switching the component off ends its own test, the controller taking it back; another player's test of another goes on
        if spec.actuation ~= nil and spec.actuation.index == entry.index then
            revealActuatedFault(target, definition, false)
            RMS_DiagnosticTool.endActuation(tool)
        end
        return "ok"
    end
    if spec.actuation ~= nil and spec.actuation.index ~= entry.index then
        RMS_DiagnosticTool.endActuation(tool)
    end
    local wasOn = spec.actuation ~= nil and spec.actuation.isOn
    local durationMs = definition.duration ~= nil and RMS_Config.DIAGNOSTIC.ACTUATION[definition.duration] or nil
    setActuation(tool, { index = entry.index, isOn = isOn,
        endTime = isOn and durationMs ~= nil and g_currentMission.time + durationMs or nil })
    if wasOn ~= isOn and tool.isClient then
        playActuationClick(target, definition)
    end
    revealActuatedFault(target, definition, isOn)
    tool:raiseDirtyFlags(spec.dirtyFlag)
    tool:raiseActive()
    return "ok"
end

---Ends the test of a component once its time runs out or its conditions fail, on the server
-- @param table tool trolley
function RMS_DiagnosticTool.updateActuation(tool)
    local spec = tool[RMS_DiagnosticTool.SPEC_TABLE_NAME]
    local actuation = spec.actuation
    if actuation == nil then
        return
    end
    if validateActuation(spec.target, ACTUATIONS[actuation.index]) ~= "ok" then
        RMS_DiagnosticTool.endActuation(tool)
    elseif actuation.endTime ~= nil and g_currentMission.time >= actuation.endTime then
        RMS_DiagnosticTool.endActuation(tool)
    end
end

---Returns how far the regeneration of the particulate filter of a machine has gone, on the server and on a client
-- @param table target machine
-- @return float progress progress, 0 to 1
function RMS_DiagnosticTool.getRegenerationProgress(target)
    return target.spec_RealisticMechanicalSystems.fuelReading.particulateFilterRegenerationMs / RMS_Config.EXHAUST.PARTICULATE_FILTER.REGENERATION_MS
end

---Returns how far a scan has gone, on the server and on a client
-- @param table tool trolley
-- @return float progress progress, 0 to 1
function RMS_DiagnosticTool.getScanProgress(tool)
    local spec = tool[RMS_DiagnosticTool.SPEC_TABLE_NAME]
    if spec.scanState ~= RMS_DiagnosticTool.SCAN.RUNNING then
        return spec.scanState == RMS_DiagnosticTool.SCAN.DONE and 1 or 0
    end
    return math.min((g_currentMission.time - spec.scanStartTime) / RMS_Config.DIAGNOSTIC.SCAN_DURATION_MS, 1)
end

---Counts a month off every licence before its last month, and ends those whose last month is over
function RMS_DiagnosticTool.advanceLicences()
    for _, tool in pairs(g_currentMission.vehicleSystem.vehicles) do
        local spec = getSpec(tool)
        if spec ~= nil and spec.hasPc then
            if spec.licenceMonths > 0 then
                spec.licenceMonths = spec.licenceMonths - 1
                tool:raiseDirtyFlags(spec.dirtyFlag)
            elseif spec.licenceDay > 1 then
                spec.licenceDay = 1
                tool:raiseDirtyFlags(spec.dirtyFlag)
            end
        end
    end
end

---Returns the days of the game left to the licence of a PC
-- @param table tool trolley
-- @return integer days days left, 0 once expired
function RMS_DiagnosticTool.getLicenceDays(tool)
    local spec = tool[RMS_DiagnosticTool.SPEC_TABLE_NAME]
    local environment = g_currentMission.environment
    local daysPerPeriod = environment.daysPerPeriod
    return math.max(spec.licenceMonths * daysPerPeriod + math.min(spec.licenceDay, daysPerPeriod) - environment.currentDayInPeriod, 0)
end

---Tells whether the licence of a PC still runs
-- @param table tool trolley
-- @return boolean isValid true while the licence runs
function RMS_DiagnosticTool.getIsLicenceValid(tool)
    return RMS_DiagnosticTool.getLicenceDays(tool) > 0
end

---Returns the yearly licence price at the game's economic difficulty
-- @return float price price
function RMS_DiagnosticTool.getLicencePrice()
    return RMS_Utils.getGamePrice(RMS_Config.DIAGNOSTIC.LICENCE_PRICE)
end

---Renews an expired licence, or returns why not
-- @param table tool trolley
-- @return string result "ok" or "money"
function RMS_DiagnosticTool.renewLicence(tool)
    if RMS_DiagnosticTool.getIsLicenceValid(tool) then
        return "ok"
    end
    local price = RMS_DiagnosticTool.getLicencePrice()
    local farmId = tool:getOwnerFarmId()
    if g_currentMission:getMoney(farmId) < price then
        return "money"
    end
    g_currentMission:addMoney(-price, farmId, MoneyType.VEHICLE_RUNNING_COSTS, true)
    local spec = tool[RMS_DiagnosticTool.SPEC_TABLE_NAME]
    startLicence(spec)
    tool:raiseDirtyFlags(spec.dirtyFlag)
    return "ok"
end

---
function RMS_DiagnosticTool:saveToXMLFile(xmlFile, key)
    local spec = self[RMS_DiagnosticTool.SPEC_TABLE_NAME]
    xmlFile:setValue(key .. "#targetUniqueId", spec.target ~= nil and spec.targetUniqueId or "")
    xmlFile:setValue(key .. "#licenceMonths", spec.licenceMonths)
    xmlFile:setValue(key .. "#licenceDay", spec.licenceDay)
end

---Writes the plugged machine, the licence, the test of a component and the scan
-- @param table spec diagnostic specialization
-- @param integer streamId stream id
local function writeState(spec, streamId)
    local target = getIsAlive(spec.target) and spec.target or nil
    streamWriteBool(streamId, target ~= nil)
    if target ~= nil then
        NetworkUtil.writeNodeObject(streamId, target)
    end
    streamWriteUIntN(streamId, spec.licenceMonths, 4)
    streamWriteUIntN(streamId, spec.licenceDay, 5)
    streamWriteUIntN(streamId, spec.actuation ~= nil and spec.actuation.index or 0, 3)
    if spec.actuation ~= nil then
        streamWriteBool(streamId, spec.actuation.isOn)
    end
    streamWriteUIntN(streamId, spec.scanState, 2)
    if spec.scanState ~= RMS_DiagnosticTool.SCAN.NONE then
        streamWriteFloat32(streamId, g_currentMission.time - spec.scanStartTime)
        streamWriteUInt8(streamId, #spec.scanFaults)
        for _, fault in ipairs(spec.scanFaults) do
            streamWriteString(streamId, fault.faultId)
            streamWriteBool(streamId, fault.isCritical)
        end
        streamWriteUInt16(streamId, #spec.scanCodes)
        for _, code in ipairs(spec.scanCodes) do
            streamWriteString(streamId, code.ecu)
            streamWriteUIntN(streamId, code.spn, 19)
            streamWriteUIntN(streamId, code.fmi, 5)
            streamWriteBool(streamId, code.isActive)
            streamWriteUIntN(streamId, code.count, 7)
        end
    end
end

---Plays the clicks of the components whose test changed, on a client
-- @param table spec diagnostic specialization
-- @param table? previous test before the change
-- @param table? previousTarget machine plugged into before the change, the one a test ended by unplugging clicks on
local function playChangedClicks(spec, previous, previousTarget)
    local target = RMS_Utils.getConnectedObject(spec) or previousTarget
    if not getIsAlive(target) then
        return
    end
    local current = spec.actuation
    local wasOn = previous ~= nil and previous.isOn
    local isOn = current ~= nil and current.isOn
    if previous ~= nil and current ~= nil and previous.index ~= current.index then
        if wasOn then playActuationClick(target, ACTUATIONS[previous.index]) end
        if isOn then playActuationClick(target, ACTUATIONS[current.index]) end
    elseif wasOn ~= isOn then
        playActuationClick(target, ACTUATIONS[(current or previous).index])
    end
end

---Reads the plugged machine, the licence, the test of a component and the scan
-- @param table spec diagnostic specialization
-- @param integer streamId stream id
-- @param table tool trolley
-- @param boolean isUpdate true for a change, false on join
local function readState(spec, streamId, tool, isUpdate)
    local previousTarget = RMS_Utils.getConnectedObject(spec)
    spec.targetObjectId = nil
    if streamReadBool(streamId) then
        spec.targetObjectId = NetworkUtil.readNodeObjectId(streamId)
    end
    spec.licenceMonths = streamReadUIntN(streamId, 4)
    spec.licenceDay = streamReadUIntN(streamId, 5)
    local previous = spec.actuation
    local index = streamReadUIntN(streamId, 3)
    setActuation(tool, index > 0 and { index = index, isOn = streamReadBool(streamId) } or nil)
    if isUpdate then
        playChangedClicks(spec, previous, previousTarget)
    end
    spec.scanState = streamReadUIntN(streamId, 2)
    spec.scanFaults, spec.scanCodes = {}, {}
    if spec.scanState ~= RMS_DiagnosticTool.SCAN.NONE then
        spec.scanStartTime = g_currentMission.time - streamReadFloat32(streamId)
        for _ = 1, streamReadUInt8(streamId) do
            table.insert(spec.scanFaults, { faultId = streamReadString(streamId), isCritical = streamReadBool(streamId) })
        end
        for _ = 1, streamReadUInt16(streamId) do
            table.insert(spec.scanCodes, { ecu = streamReadString(streamId), spn = streamReadUIntN(streamId, 19), fmi = streamReadUIntN(streamId, 5),
                isActive = streamReadBool(streamId), count = streamReadUIntN(streamId, 7) })
        end
    end
    writeScreen(spec)
end

---Called on server side on join
-- @param integer streamId stream id
function RMS_DiagnosticTool:onWriteStream(streamId)
    writeState(self[RMS_DiagnosticTool.SPEC_TABLE_NAME], streamId)
end

---Called on client side on join
-- @param integer streamId stream id
function RMS_DiagnosticTool:onReadStream(streamId)
    readState(self[RMS_DiagnosticTool.SPEC_TABLE_NAME], streamId, self, false)
end

---Called on server side on update
-- @param integer streamId stream id
-- @param Connection connection connection
-- @param integer dirtyMask dirty mask
function RMS_DiagnosticTool:onWriteUpdateStream(streamId, connection, dirtyMask)
    if not connection:getIsServer() then
        local spec = self[RMS_DiagnosticTool.SPEC_TABLE_NAME]
        local changed = bitAND(dirtyMask, spec.dirtyFlag) ~= 0
        streamWriteBool(streamId, changed)
        if changed then
            writeState(spec, streamId)
        end
    end
end

---
function RMS_DiagnosticTool:onReadUpdateStream(streamId, timestamp, connection)
    if connection:getIsServer() and streamReadBool(streamId) then
        readState(self[RMS_DiagnosticTool.SPEC_TABLE_NAME], streamId, self, true)
        self:raiseActive()
    end
end
