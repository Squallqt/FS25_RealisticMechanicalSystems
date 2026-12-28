-- Copyright © 2026 Squallqt. All rights reserved.

---Drive of a machine pushed by hand: the game gives it an engine, that only stands for the push of the player
RMS_PushDrive = {}

---Sets the push drive to automatic direction and gears
-- @param table vehicle machine pushed by hand
local function configure(vehicle)
    local motorized = vehicle.spec_motorized
    motorized.directionChangeMode = VehicleMotor.DIRECTION_CHANGE_MODE_AUTOMATIC
    motorized.gearShiftMode = VehicleMotor.SHIFT_MODE_AUTOMATIC
    motorized.motor:setDirectionChangeMode(motorized.directionChangeMode)
    motorized.motor:setGearShiftMode(motorized.gearShiftMode)
end

---
function RMS_PushDrive.prerequisitesPresent(specializations)
    return SpecializationUtil.hasSpecialization(PushHandTool, specializations)
end

---
function RMS_PushDrive.registerEventListeners(vehicleType)
    for _, name in ipairs({ "onLoad", "onUpdate", "onRegisterActionEvents", "onVehicleSettingChanged" }) do
        SpecializationUtil.registerEventListener(vehicleType, name, RMS_PushDrive)
    end
end

---
function RMS_PushDrive:onLoad(savegame)
    configure(self)
end

---
function RMS_PushDrive:onUpdate()
    if not self.isServer then
        return
    end
    local motorState = self:getMotorState()
    if self:getIsControlled() and (motorState == MotorState.OFF or motorState == MotorState.IGNITION) then
        self:startMotor(false)
    elseif not self:getIsControlled() and (motorState == MotorState.STARTING or motorState == MotorState.ON) then
        self:stopMotor(false)
    end
end

---
function RMS_PushDrive:onRegisterActionEvents()
    if self.isClient then
        self:clearActionEventsTable(self.spec_motorized.actionEvents)
    end
end

---
function RMS_PushDrive:onVehicleSettingChanged(gameSettingId)
    if gameSettingId == GameSettings.SETTING.DIRECTION_CHANGE_MODE
        or gameSettingId == GameSettings.SETTING.GEAR_SHIFT_MODE then
        configure(self)
    end
end
