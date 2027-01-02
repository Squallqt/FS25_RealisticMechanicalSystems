# RMS for modders and testers

[Back to the README](../README.md)

## For Modders

RMS lends its readings to cabs and to other mods. They read what the player already knows of a machine and change nothing on it. The names below stay the same from one release to the next.

### In the XML of a machine or a screen

RMS adds these values to the dashboards of the game: `rms.lamp`, `rms.fourWheelDrive`, `rms.differentialLock`, `rms.parkBrakeEngaged`, `rms.gearboxOilTemperature` (up to 150 °C, 0 on a machine whose RMS dashboard does not show it) and `rms.circuitVoltage` (up to 30 V). Needles and bars start at 0. Without power each of these figures reads 0 and each of these states is off, as on the RMS dashboard. `rms.lamp` takes the lamp in `rmsLamp` and lights with the one of the RMS dashboard, blinking included: `pto`, `frontDrive` and `diffLock` for their faults, and also while they are engaged; `rmsLampColor` (`RED`, `AMBER`, `GREEN` or `BLUE`) keeps it to one colour.

```xml
<rms>
    <dashboards>
        <dashboard displayType="VISIBILITY" valueType="rms.lamp" rmsLamp="engineOil" node="lampOil"/>
    </dashboards>
</rms>
```

`vehicle.rms.dashboards` is read by RMS alone. The same line also works in `vehicle.dashboard.default` and in a shared screen, where the game skips it with a warning in the log when RMS is missing.

Lamps: `engineOil`, `battery`, `coolant`, `engine`, `brakes`, `parkBrake`, `preheat`, `particulateFilter`, `adBlue`, `service`, `gearboxOil`, `gearbox`, `pto`, `frontDrive`, `diffLock`, `fanReversal`, `tractionBattery`, `limitedPower` and `warning`.

### In Lua

Read the table once the savegame is loaded: a mod whose name comes first is loaded before RMS.

```lua
local api = FS25_RealisticMechanicalSystems ~= nil and FS25_RealisticMechanicalSystems.RMS_Api or nil
```

| Function | Returns |
| --- | --- |
| `getIsTracked(vehicle)` | `true` when RMS follows the machine |
| `getLamps(vehicle)` | `OFF`, `AMBER`, `RED`, `GREEN` or `BLUE` for each lamp the machine carries, blinking with the RMS dashboard while it shows this machine, steady otherwise |
| `getGauges(vehicle)` | `coolantTemperature`, `gearboxOilTemperature`, `voltage` and `engineLoad` (0 to 1), those its dashboard shows now |
| `getDrivetrain(vehicle)` | `fourWheelDrive`, `differentialLock`, `isAutomatic` and `parkBrake` |
| `getReportedCondition(vehicle)` | `condition`, `text`, `isComplete`, `systems` and `hours` since, from the last inspection, or from a complete one before it while both hold; `isOutdated` once that inspection no longer holds, as the workshop shows it |
| `getKnownFaults(vehicle)` | `name`, `stageText`, `stage` and `stageCount` of each breakdown the player found |
| `getNextService(vehicle)` | `text`, `isOverdue`, and `hoursLeft` or `monthsLeft` |
| `getGreasing(vehicle)` | `duePoints`, `totalPoints` and `status` (`done`, `due` or `late`), implements included |
| `getTyres(vehicle)` | `name`, `position`, `isTrack`, `text` and `job` for each axle, implements included; `job` is `replace`, `repair` or `inflate`, `nil` with nothing to do now |
| `getWorkshop(vehicle)` | `text` and `hoursLeft` of the work under way |
| `getEnginePower(vehicle)` | the power the software and the derates leave, then the stock power (kW); the loss of a breakdown is left out |

A function returns `nil` on a machine RMS does not follow, `getIsTracked` `false` and `getTyres` an empty list. `RMS_Api.VERSION` is `1`.

## Debug Window

`Debug Window` in the RMS settings, or `Alt Gr + F5` (`Ctrl + Right Alt + F5`, which can be reassigned in the controls), opens a window over the machine you drive, if RMS tracks it. It never takes the mouse: you keep driving. The same key turns its pages, then closes it:

- `Live`: the machine and what it tows seen from above, each wheel beside what it reads, and around them everything the machine lives right now by theme, from electrics, fluids and heat to drivetrain, work, lamps and codes, with the condition of each system, its part most at risk, what wears it and why, and its faults. A line runs from the machine to each theme: green while it runs, grey at rest, orange when something is wrong, red for a fault you already see or a red lamp. A value that changes state lights up green for three seconds, a wrong one stays orange. A chart keeps the last five minutes, as long as the window stays open on the machine; in a workshop, the work in progress takes its place.
- `Parts`: every part of every system with its wear, its chance of failing, what wore it since it was fitted and the cover it still has, a dot marking the parts a cause wears beyond their normal rate right now. The services and the warranty stand beside them.

Everything shows at once and nothing scrolls. When a machine has too many faults or tows too many wheels for one page, the rest goes on the next, reached with the same key. The window never opens by itself when a game loads. In multiplayer only admins see it, each opening and closing their own, the server sending the reading twice a second while it is open. Its texts are in English only.

`Detailed Log` in the same settings writes the detailed RMS logs to the console, to attach to a bug report, without opening the window; it is saved with the game and shared with every player of a server.

## Console Commands

These commands serve to test the mod. Unless noted, a command acts on the vehicle you sit in, which RMS must track. On a server the commands run on the server: only an admin can use them, and the answer comes back to that admin's console.

| Command | Description |
| --- | --- |
| `rms_listFaults` | Lists every breakdown ID with its part, its number of stages and, when the part fails in several ways, how many; works outside a vehicle |
| `rms_addFault [id] [stage] [way]` | Adds a breakdown at stage 1 or at the given stage, on a random part of the machine without an ID. It arrives unidentified, as in play: the workshop lists it once an inspection, or a maintenance that looks for it, has found it. A part that fails in several ways takes the given way, or one at random; `rms_listFaults` tells how many ways each has. A filter breakdown clogs its filter to that stage. `MAINTENANCE_DEFECTIVE_SUPPLIES` fits a defective filter, way 1 the hydraulic filter, way 2 the transmission filter |
| `rms_removeFault [id]` | Removes one breakdown, or all of them without an ID; removing a filter breakdown fits a new filter |
| `rms_setFaultStage [id] [stage\|reverse]` | Advances one breakdown, selects an existing stage or steps back; without an ID, advances all where possible |
| `rms_setOverallCondition <0.0-1.0>` | Sets Condition on every enabled system, every part worn alike |
| `rms_setPartWear <id> <wear>` | Sets the wear of one part of the vehicle, named by its breakdown ID: `1.0` is a whole machine life, more is allowed. Prints the risk of the part against that of a new one; the next draw starts from the wear set. An unknown ID lists the parts of the vehicle |
| `rms_setServiceIntervals [intervals] [engine\|transmission\|hydraulic\|coolant]` | Sets how many service intervals a clock has run since its last service: `0` just serviced, `1` due, more when overdue. Sets the four clocks without a clock name; defaults to `0`. The dates of the last services do not change |
| `rms_setFluidLevel <0.0-1.0> [engine\|transmission\|hydraulic\|coolant]` | Sets the level of the engine oil, gearbox oil, hydraulic fluid and coolant, or of the one named: `1` full, `0.85` at the minimum mark of the gauge. The fluid in the circuit stays the same, its mixture, age and grade unchanged; a common sump takes the gearbox and the hydraulics as one |
| `rms_setGreasing <0.0-1.0>` | Sets how much of each greasing interval is left on the machine and the implements attached to it: `1.0` just greased, `0` every grease point due at once |
| `rms_setClogging <0.0-1.0> [radiator\|airfilter]` | Sets the clogging of the radiator and the air filter, or of the one named: `0` clean, `1` fully clogged. A quarter of the air filter's clogging is embedded dust the Air Blower cannot remove, as in play |
| `rms_setTyreWear <0.0-1.0> [front\|rear\|support\|towed\|left\|right] [0.0-1.0]` | Sets the tread gone from the tyres and tracks of the machine and what it tows, or from those named, several joined by a dash as `front-left`: `0` new, `0.75` to replace, `1` smooth; the last number is the share worn on roads |
| `rms_setTyreAge <years> [front\|rear\|support\|towed\|left\|right]` | Sets the age of the rubber: cracking from `10` to `14` years, `7` to `10` on a harvester |
| `rms_setTyreAir <bar\|road\|field> [front\|rear\|support\|towed\|left\|right]` | Sets the pressure of the tyres: in bar, `road` for the one of roads, `field` for the lowest one of fields |
| `rms_setPuncture <slow\|fast\|none> [front\|rear\|support\|towed\|left\|right]` | Makes a hole in the tyres: `slow` empties them in ten hours, `fast` in minutes and cannot be repaired, `none` makes them whole again |
| `rms_setSoot <0.0-1.44>` | Sets the soot of the particulate filter: `1` calls a regeneration, `1.44` saturates the filter |
