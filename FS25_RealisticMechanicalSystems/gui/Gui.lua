-- Copyright © 2026 Squallqt. All rights reserved.

---Profiles, atlases, frames and screens of the mod, in loading order
RMS_Gui = {}

local modDirectory = g_currentModDirectory

RMS_Gui.ATLASES = {
    { "rms_pageIcon", "images/menuIcon.xml" },
    { "rms_WorkshopFluids", "gui/workshopFluids.xml" },
    { "rms_LevelGauge", "gui/levelGauge.xml" },
    { "rms_Tyres", "gui/tyres.xml" },
    { "rms_Gauge", "gui/gauge.xml" },
    { "rms_Machines", "gui/machines.xml" },
    { "rms_Diagnostic", "gui/diagnostic.xml" },
    { "rms_DiagnosticPc", "gui/diagnosticPc.xml" },
    { "rms_Hud", "hud/hud.xml" },
    { "rms_HudGlass", "hud/hudGlass.xml" },
    { "rms_LampGlow", "hud/lampGlow.xml" },
    { "rms_ProgressRing", "hud/progressRing.xml" },
    { "rms_Hitch", "hud/hitch.xml" },
    { "rms_ChartLine", "gui/chartLine.xml" },
    { "rms_GreasePin", "gui/greasePin.xml" }
}

-- a frame loads before anything that references it
RMS_Gui.FRAMES = {
    { RMS_ConditionCardFrame, "RMS_ConditionCardFrame", "gui/ConditionCardFrame.xml" },
    { RMS_GreasePinFrame, "RMS_GreasePinFrame", "gui/GreasePinFrame.xml" },
    { RMS_WorkshopStatusFrame, "RMS_WorkshopStatusFrame", "gui/WorkshopStatusFrame.xml" },
    { RMS_ReportFrame, "RMS_ReportFrame", "gui/ReportFrame.xml" },
    { RMS_WorkshopSummaryFrame, "RMS_WorkshopSummaryFrame", "gui/WorkshopSummaryFrame.xml" },
    { RMS_WorkshopDiagnosticFrame, "RMS_WorkshopDiagnosticFrame", "gui/WorkshopDiagnosticFrame.xml" },
    { RMS_WorkshopInterventionsFrame, "RMS_WorkshopInterventionsFrame", "gui/WorkshopInterventionsFrame.xml" },
    { RMS_WorkshopRecordFrame, "RMS_WorkshopRecordFrame", "gui/WorkshopRecordFrame.xml" }
}

RMS_Gui.DIALOGS = {
    { RMS_WorkshopWindow, "RMS_WorkshopWindow", "gui/WorkshopWindow.xml" },
    { RMS_FootCheckWindow, "RMS_FootCheckWindow", "gui/FootCheckWindow.xml" },
    { RMS_TyreWindow, "RMS_TyreWindow", "gui/TyreWindow.xml" },
    { RMS_LeaseReturnWindow, "RMS_LeaseReturnWindow", "gui/LeaseReturnWindow.xml" },
    { RMS_DiagnosticScreen, "RMS_DiagnosticScreen", "gui/DiagnosticScreen.xml" }
}

---Loads the profiles and the atlases
function RMS_Gui.loadResources()
    g_gui:loadProfiles(modDirectory .. "gui/guiProfiles.xml")
    for _, atlas in ipairs(RMS_Gui.ATLASES) do
        g_overlayManager:addTextureConfigFile(modDirectory .. atlas[2], atlas[1])
    end
end

---Loads the frames, before the fleet page places one in the shop menu
function RMS_Gui.loadFrames()
    for _, entry in ipairs(RMS_Gui.FRAMES) do
        g_gui:loadGui(modDirectory .. entry[3], entry[2], entry[1].new(), true)
    end
end

---Loads the dialogs, then the strokes they draw
function RMS_Gui.loadScreens()
    for _, entry in ipairs(RMS_Gui.DIALOGS) do
        local dialog = entry[1].new()
        g_gui:loadGui(modDirectory .. entry[3], entry[2], dialog)
        entry[1].INSTANCE = dialog
    end
    RMS_ProgressRing.createOverlays()
    RMS_HitchAim.createOverlays()
    RMS_TyrePanel.createOverlays()
    RMS_DebugCanvas.createOverlays()
    RMS_Chart.createOverlays()
end

---Deletes the dialogs and the strokes they draw
function RMS_Gui.deleteScreens()
    for _, entry in ipairs(RMS_Gui.DIALOGS) do
        local class, name = entry[1], entry[2]
        -- its own instance, not the one of the game's dialog it extends
        local dialog = rawget(class, "INSTANCE")
        if dialog ~= nil then
            g_gui.guis[name]:delete()
            dialog:delete()
            g_gui.guis[name], g_gui.nameScreenTypes[name] = nil, nil
            g_gui.screens[class], g_gui.screenControllers[class] = nil, nil
            class.INSTANCE = nil
        end
    end
    RMS_ProgressRing.deleteOverlays()
    RMS_HitchAim.deleteOverlays()
    RMS_TyrePanel.deleteOverlays()
    RMS_DebugCanvas.deleteOverlays()
    RMS_Chart.deleteOverlays()
end
