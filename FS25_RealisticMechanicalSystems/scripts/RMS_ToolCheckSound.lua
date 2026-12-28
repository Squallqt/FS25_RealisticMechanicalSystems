-- Copyright © 2026 Squallqt. All rights reserved.

---Sound of the check of a trailer or an implement on foot, one gesture after the other
RMS_ToolCheckSound = {}

local RMS_ToolCheckSound_mt = Class(RMS_ToolCheckSound)

local modDirectory = g_currentModDirectory

local STEPS = {
    { name = "toolCheckJoint", time = 200 }, -- ms
    { name = "toolCheckShake", time = 1100 },
    { name = "toolCheckPanel", time = 2250 },
    { name = "toolCheckSheet", time = 2850 },
    { name = "toolCheckSpanner", time = 3500 },
    { name = "toolCheckSpanner", time = 4150 }
}

local runs = {}

---Returns the samples of a vehicle, loaded at its first check
-- @param table vehicle trailer or implement
-- @return table samples samples by name
local function getSamples(vehicle)
    local spec = vehicle.spec_rmsImplementGreasing
    if spec.checkSamples == nil then
        local soundsFile = loadXMLFile("rmsToolCheckSounds", modDirectory .. "sounds/rms_sounds.xml")
        spec.checkSamples = {}
        for _, step in ipairs(STEPS) do
            if spec.checkSamples[step.name] == nil then
                spec.checkSamples[step.name] = g_soundManager:loadSampleFromXML(soundsFile, "sounds", step.name, modDirectory,
                    vehicle.components, 1, AudioGroup.VEHICLE, vehicle.i3dMappings)
            end
        end
        delete(soundsFile)
    end
    return spec.checkSamples
end

---Stops the sound of a check
-- @param table vehicle trailer or implement
local function stop(vehicle)
    local run = runs[vehicle]
    if run ~= nil then
        g_currentMission:removeUpdateable(run)
        g_soundManager:stopSamples(run.samples)
        runs[vehicle] = nil
    end
end

---Counts a player who checks a vehicle or leaves it, its sound playing from the first one to the last one
-- @param table vehicle trailer or implement
-- @param boolean isChecking true when a player starts, false when one ends
function RMS_ToolCheckSound.setChecking(vehicle, isChecking)
    local run = runs[vehicle]
    if isChecking and vehicle.isClient then
        if run == nil then
            run = setmetatable({ samples = getSamples(vehicle), players = 0, nextStep = #STEPS + 1 }, RMS_ToolCheckSound_mt)
            runs[vehicle] = run
            g_currentMission:addUpdateable(run)
        end
        -- the gestures of a second player follow those of the first
        if run.nextStep > #STEPS then
            run.elapsed, run.nextStep = 0, 1
        end
        run.players = run.players + 1
    elseif run ~= nil then
        run.players = run.players - 1
        if run.players == 0 then
            stop(vehicle)
        end
    end
end

---Deletes the samples of a vehicle
-- @param table vehicle trailer or implement
function RMS_ToolCheckSound.delete(vehicle)
    stop(vehicle)
    g_soundManager:deleteSamples(vehicle.spec_rmsImplementGreasing.checkSamples)
end

---
function RMS_ToolCheckSound:update(dt)
    self.elapsed = self.elapsed + dt
    local step = STEPS[self.nextStep]
    while step ~= nil and self.elapsed >= step.time do
        g_soundManager:playSample(self.samples[step.name])
        self.nextStep = self.nextStep + 1
        step = STEPS[self.nextStep]
    end
end
