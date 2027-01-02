-- Copyright © 2026 Squallqt. All rights reserved.

---End of the loading of a vehicle, kept from stopping the loading of the next ones
RMS_Loading = {}

---Names in the log a vehicle whose loading did not reach its end
-- @param table vehicle vehicle
local function checkFinish(vehicle)
    if vehicle.vehicleLoadingData ~= nil then
        Logging.xmlError(vehicle.xmlFile, "The loading of this vehicle stopped before its end, see the error above")
    end
end

---
Vehicle.onFinishedLoading = Utils.overwrittenFunction(Vehicle.onFinishedLoading, function(vehicle, superFunc)
    if vehicle.spec_rmsTyreWear == nil then
        superFunc(vehicle)
        return
    end
    g_asyncTaskManager:addTask(function()
        if not vehicle.isDeleted then
            superFunc(vehicle)
        end
    end)
    -- the game stays on a step that fails without another one behind it
    g_asyncTaskManager:addTask(function()
        if not vehicle.isDeleted then
            checkFinish(vehicle)
        end
    end)
end)
