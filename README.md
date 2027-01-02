> [!NOTE]
> This README is being reworked and will be fully revised soon.

# FS25_RealisticMechanicalSystems

In-depth vehicle wear, failure, diagnostics, maintenance, and repair system for Farming Simulator 25.

[![Version](https://img.shields.io/badge/version-1.0.0.0--beta.7-blue.svg)](#)
[![FS25](https://img.shields.io/badge/FS25-compatible-green.svg)](https://farming-simulator.com/)
![Multiplayer](https://img.shields.io/badge/multiplayer-supported-success.svg)
![Languages](https://img.shields.io/badge/languages-27-blue.svg)
[![License](https://img.shields.io/badge/license-All_Rights_Reserved-red.svg)](LICENSE)
[![Ko-fi](https://img.shields.io/badge/Ko--fi-support_my_work-FF5E5B.svg?logo=kofi&logoColor=white)](https://ko-fi.com/squallqt)

Every machine is built from up to 8 individual systems, each with its own condition, its own wear factors, and its own way of failing. Service on schedule, work the machine within its limits, and watch for the early symptoms: the cheapest repair is always the one you catch first.

Singleplayer, multiplayer, and dedicated server.

Electric vehicles are tracked with the parts they really have: an electric motor, a traction battery and power electronics.

## Quick Start

Three rules are enough to play without constant breakdowns:

1. **Follow the service recommendation.** Maintenance spacing adapts each vehicle’s service intervals to your playing time, shown in whole hours; each fluid can also reach its calendar limit. The workshop, the pre-use check and the fleet menu (`P` key) all name the same next service and say when it falls due, in hours, or in months when the date comes first; the dashboard screen of a machine with controllers writes `Due`. Then run `Maintenance`.
2. **Prepare your machines daily.** Hold `R` near a vehicle for a pre-use check, clean it with the `Air Blower`, and grease what needs greasing with the `Grease Gun`.
3. **Spare your machines.** If it would damage a real machine, it damages this one: overloading, overheating, cold-engine work, labouring at low revs, oversized implements, speed over rough ground.

## Core Mechanics

RMS tracks the wear of every tyre and track, down to the millimetre, and the wear of the parts of each system, the Condition each system draws from them, plus the Service of the fluids on one maintenance schedule.

- **Parts**: each system is made of the parts that fail in it, the oil pump, the valve train and the turbocharger of an engine, the brakes, the wheel bearings and the steering linkage of a chassis. Every part wears with the hours of its system, and faster under what wears it on a real machine: driving against the applied parking brake wears the parking brake, an engine pushed cold its valve train, an overdue service its oil pump. A cause known to wear no part in particular wears the whole system evenly. The causes of each part come from manufacturer manuals and published studies.
- **Condition**: health and remaining service life of a system, the average of its parts. It drops about `1%` per operating hour under normal use, faster under harsh use, and very slowly on a vehicle stored outdoors. A repair renews the part it replaces; an `Overhaul` renews every part of the system, or of the machine, it covers.
- **Service**: the state of oils, filters, and fluids. It falls with operating hours. A fluid left past its interval costs nothing at first, doubles the wear of the systems it covers at 1.7 intervals, and keeps rising from there. Restored by `Maintenance`.

After a `Standard` inspection, the report rates each condition in words, `Excellent`, `Good`, `Fair`, `Poor` or `Very poor`, and the service as `Up to date`, `Due soon` over the last fifth of its interval, or `Overdue`. Exact percentages are shown by a `Complete` inspection or an overhaul report. A `Complete` inspection is slow and expensive, and rarely worth it: following the recommended interval works better than measuring.

A report describes the machine on the day it was written, its service in a word: up to date, due soon or overdue. The next service shown elsewhere is always today's. `Last check` gives its age in hours of work. Once the machine shows a fault the report did not list, has worked half a service interval since, or half its shortest calendar limit has gone by (6 months for an engine oil changed every 12), the report stays on screen greyed out under a `Recheck` mark, in the fleet menu, the workshop, the vehicle list of the game's statistics page and the box shown when you look at the machine. An inspection, a maintenance or an overhaul writes a new one.

Each report also tells how much faster than normal the machine has worn since RMS follows it, the years of its previous owner included when it was bought used, and the three causes that weighed the most, such as an overloaded engine, rough ground or late servicing. The pace reads green while it stays normal, then yellow, orange and red as it reaches twice the normal wear. Reports written before this version do not have it.

## Wear Factors

Normal wear depends on system activity. Hydraulics, PTO and harvesting parts wear only while active; a fan clutch only while it drives its fan and a bulb while it is lit. An engine idling on a machine standing still wears itself, its gearbox and its cooling by the turns it makes: about four tenths of normal at `850 rpm` for an engine rated at `2,100 rpm`. A stopped machine ages slowly outdoors and not at all under cover, and so does the chassis of a machine standing with its engine running. Overdue service adds wear while the affected system operates, and goes on adding the later it runs: up to nearly six times normal wear on the engine, the gearbox, the hydraulics or the cooling, near 2.6 intervals after their service. A defective filter left by cheap maintenance wears its circuit as a bypassed filter does.

| System | Wear factors |
| --- | --- |
| **Engine** | Torque beyond the engine's rating, the wear growing with its power 10/3; labouring at full load under the speed of its peak torque, where the block keeps carrying that peak torque; running colder than `55C`; overheating above `94C`, its life halved every `10C`; overdue service |
| **Transmission** | Drive torque beyond the engine's rating, the wear growing with its fourth power, and the peak torque while the engine labours under its speed; driveline windup; oil colder than `10C`; oil hotter than `93C`, its life halved every `10C`; overdue service; a clogged or defective filter. Wheels that slip add nothing: the torque that slips them already counts |
| **Hydraulics** | Pump running whenever the engine runs; a load on its way up, raised by the linkage, a loader or forks, in proportion to its weight: the implement, the bucket and what it holds, a bale or a pallet; a load held raised costs nothing more; an implement bouncing on the linkage over rough ground, in proportion to its weight and in full from a third of the machine's own; hydraulic movements, and while they last oil colder than `-5C` or hotter than `82C`, its life halved every `10C`, and overdue service; a clogged or defective filter |
| **Cooling** | Engine above `100C` or electric drive above `65C`, its life halved every `10C`; overdue service; the fan clutch wears while it drives the fan, the thermostat at least `95%` open |
| **Electrical** | Rain, snow, or hail on an outdoor vehicle; a starter heated past what its winding takes, its life and that of its relay halved every `10C`; engine above `94C`, its life halved every `10C`; shaking harder than a field crossed at `20 km/h`, a quarter as hard as on the chassis; the bulbs while they are lit |
| **Chassis** | Poor lubrication on machines that require greasing; shaking harder than a field crossed at `20 km/h`, rising with the cube of its strength up to that of `50 km/h`, the same on a field as on a track; a collision that stops the machine dead or takes `10 km/h` or more off it at once, faster than its tyres could ever slow it, which costs `1%` of Condition per `10 km/h` lost, up to `5%`, at the default `Machine Service Life` and more on a shorter one; turning the steering at a standstill, counted by how far the wheels are turned and scaled by the grip of the ground and the load the steered axle really carries, wheels held turned costing nothing short of their stop; pushing the steering against its stop; braking a trailer too heavy for the machine, by how far the pedal is pressed, or driving against the parking brake |
| **Fuel** | The dirt of the fuel, thicker as the tank empties: nothing above half a tank, then up to half again the wear of the injection pump and injectors near empty; a fuel filter left a third of an interval past its change, which lets the dirt through and wears the pump and injectors 2.5 times as fast until it is changed; fuel colder than `5C`; an engine injecting more than its stock full delivery, as once remapped. The fuel filter itself clogs half as fast on a full tank, at its normal pace at half, half again as fast near empty |
| **PTO** | Active drive; PTO load above `60%`, reaching its full factor at `90%`, then overload up to `120%`; the shaft of a towed implement bent in a turn, each joint wearing with its angle and the torque it carries, a message at the centre telling the driver to steer less or disengage the PTO once a cross bends past `25°`, the angle it takes in continuous work; a towed implement turns on the wide-angle joint at the tractor, a straight shaft wears nothing more; a mounted implement works with its shaft aligned and turns unloaded once raised, so raising it with the PTO turning wears and breaks nothing; a front shaft bent too far damages the front PTO clutch, never the rear output shaft; every engagement wears the clutch of its own side, front or rear, as the square of the engine speed and harder with a bigger implement, the speed the tractor already holds for an implement turning not counting, so that a second implement turned on after the first engages as at idle at the other end of the tractor, and costs nothing on the same PTO; sprayers and spreaders are spared engagement wear |
| **Harvesting** | Self-propelled harvesters only, in place of the PTO, and only while harvesting: the processing effort of the crop the header takes in, field bonuses included, from its grain, straw and kind, against the effort of the machine at full work, the one it takes while the harvest takes all the engine's power, faster beyond it, when the overloaded engine pulls the parts down and they turn slower under more torque; a grain flow beyond that of full work on the grain elevators; a chopper loaded beyond its full work by the straw it chops; stones taken in by a header cutting at the ground, never by one cutting high under the pods or heads, as for canola, sorghum or sunflower; rice straw on the rasp bars and the concave; a damp crop or rain on the separation, the sieves, the chopper and the belts; late greasing on the chains and bearings. The header drive of a combine or a forage harvester wears only while the header turns: its belt and its driveline U-joints with the hours, the U-joints and the slip clutch faster once the header's greasing is late, and the slip clutch when the header is engaged with the engine revved above the speed the machine holds for what already turns, as when driving with the throttle down: the header then slips it until up to speed, heard for nearly 2 seconds at full revs. Engaged at idle, or with the threshing already running, which holds the engine at its working speed as a driver who engages at idle then speeds up, it does not slip. With Realistic Harvesting installed, its measured processing power and crop moisture set the effort, at the share of the engine it shows; with its Engine Power Limit set to Arcade, RMS measures the effort as without it. The engine load is the power the harvest takes, as Realistic Harvesting shows it when installed, except on its Arcade setting, and otherwise as RMS computes it on combines, forage harvesters and beet, potato and cotton harvesters: the power gauge shows it up to 100 %, its squares and its figure always together and refreshed with Realistic Harvesting's own figure while its screen shows the machine, and the cab screens, the fuel, the engine sound, heat and wear follow it; this load never slows the harvester you drive, while a worker eases off under the overload as on any work. The power gauge turns amber only at 100 %; past it, the engine pulls down its torque curve toward its peak torque as the harvest asks more, heard and on the rev counters, comes back up as the harvest eases, and wears as overloaded the further it pulls down. Whatever the setting, the harvesting parts never get more power than the engine gives |

AI workers use the same wear model, minus what a careful driver avoids and a worker cannot: working the machine before it has warmed up, the PTO shaft bent in their automated headland turns, engaging the PTO or the header above idle, turning the steering at a standstill, driveline windup and collisions. Otherwise they are protected by behaviour: the helper drives like a careful driver. It slows down as soon as the machine counts an overload, whether from low revs, a long hard pull, overheating or a harvest beyond full work, never below `5 km/h`, the game's own field work floor, and picks its pace back up once the load eases. It never stalls and is never blocked by a hard start. An overload never sends it home. It stops on a breakdown that leaves the machine unable to work, and when it holds its throttle open for `20` seconds without moving a metre, pushing against a wall, a bank or anything it cannot get past: the game then reports the worker blocked by an object, as the game alone would leave it pushing for good. Waiting for a vehicle in its way never counts. The game's helpers, Courseplay and AutoDrive are all driven this way, contract machines included, except that AutoDrive keeps its own way out when stuck, and the player's cruise control speed is never touched.

## Tyres and Tracks

Every tyre and track wears on its own, on machines, trailers and implements, and you see it: the lugs shorten millimetre by millimetre, their edges round off in the field and their tops flatten on roads, down to a smooth tyre, and the machine stands lower on them. The heights of new lugs are those of the maker where it publishes them.

- **What wears them**: the hours they roll under load in the field, three times as fast on roads, nothing at idle, nothing on snow. Past `15%` of slip a tyre wears in proportion to it, four times as fast at `60%`, and one that carries half more than its size allows three times as fast. Trucks, cars, trailers and wheeled implements count the distance instead. At the default `Machine Service Life`, in normal use, a tractor over `180 hp` calls new front tyres after about `21 h` on the hour meter and rear ones after `33 h`, a trailer after about `1,000 km`. Tyres and tracks last in proportion to this setting: twice the hours, twice the life.
- **Support wheels**: the gauge wheels and the packer tyres of an implement wear too, by the distance they roll on the ground, and count together as one axle to check and replace. The game gives them neither load nor slip, so they change nothing to the driving. A spare wheel does not wear.
- **What you lose**: nothing until three quarters of the lug are gone, where a tyre is due. Past that, grip off the roads falls to half of it: the machine slips more and pulls less. On roads nothing changes.
- **Age**: rubber starts to crack after `10` years of the game calendar, `7` on a harvester; the cracks spread until `14` years, `10` on a harvester, when the tyre calls its replacement whatever lug it has left.
- **Air pressure**: each tyre has a pressure for roads and a lower one for the field, both read in the load table of its maker for its model, its size and the heaviest load it carries, a tractor with its implement raised, a trailer full. Axles close together under the same tyres share their load and have the same pressure, as on the hydraulic running gear of a slurry tanker, and a trailer or an implement towed by its drawbar gets `0.4 bar` more for roads, as tyre makers ask for road transport, within the highest pressure of its tyre and `3.5 bar`; a tyre whose table already asks for more keeps the pressure of its table. Too low on roads, a tyre wears faster: a tenth under the pressure of its table takes about `15%` off its life. In the field its lower pressure wears it no more and gives a field machine more grip, by `7%` of pull from `1.5` down to `0.9 bar`. A tyre loses `1 psi` a month of the game calendar when new, `2 psi` at its age limit: left alone, `1.2 bar` is down to `0.8 bar` after six months. A soft tyre squats, and the machine leans on it; one inflated over its road pressure stands higher, by `2.7 cm` on a loaded 650/65 R42 from `1.5` to `3.5 bar`. The road tyres of trucks and cars have one pressure alone, for roads: by its load for a truck, about `6 bar` under `3 t` on a 385/65 R22.5, `2.1 bar` for a car, `1.4 bar` for a utility vehicle or a quad. Farm tyres fitted on such a vehicle keep both pressures, the lower one giving it no more grip.
- **Punctures**: very rare, trucks and cars included, one per machine for about `420 h` on the hour meter at the default `Machine Service Life`, the rate farm press counted on machines it followed for years, and twice that on a field with stones. A stone cuts the tyre, which empties in one or two minutes, up to five on the largest ones, and cannot be repaired. A hole in the tread, as stubble makes, empties it in a night and can be. You hear the air escape as you walk past. A flat tyre folds under its rim and lets the machine down on that corner, unless a twin or the other wheels hold it up, and a tyre that rolls flat is lost: stop first.
- **Reading a wheel**: on foot, look at a wheel and a card opens beside it with its place, brand, model and size, the lug left against the height it is replaced at, its pressure on a gauge with the ones for the field and for roads, what they do to the grip and the wear, and what wears it the most: normal use, roads, slip, overload or low pressure. The pre-use check sets every wheel around the machine seen from above, gives this cause on the card of each on a machine of one or two axles, and once a tyre is worn its remarks name what wears the worst one, unless that is normal use. Trailers and implements have the same check, with `R`.
- **Changing them**: `Tyres and Tracks` in the workshop, by axle or all at once, at the price of their size and the hours of their fitting. `Used` tyres cost less and come with the wear and the age the quote shows for each axle before you accept. `Repair` closes a hole in the tread, in about the time of fitting the tyre, and `Pressure` sets every tyre back to its road pressure for a minute of labour each, which every maintenance does too. On tyres set by Variable Tire Pressure, the workshop stores the right pressures in the cab instead, the road one and, when the tyre cannot take it, the field one, and each axle keeps the setting it was on; a tyre that needs more than the `2.4 bar` of that mod keeps it until the next setting from the cab. A trailer or an implement is changed at once, from the `Tyres and Tracks` button of the game's workshop. Wheels changed in the shop come with new tyres, and the ones you put back return with their wear.
- **Buying and returning**: a used machine arrives on the tyres its hours left it. A sale takes off what they are worn beyond those of an average machine, and a lease bills them past half their lug. Both also take a punctured tyre at the price of its repair, and a lost one at that of its replacement.

`Tyre and Track Wear` in the settings turns it off: tyres look and grip as new, nothing is billed, and the wear they had is kept.

## Breakdowns

A breakdown is a part that fails. Bearings, clutches, seals, pumps, valves, electronics and batteries each fail in their own way: most fail at random with a risk that rises little with age, a few wear out and fail more readily as they age, and electronics fail most when new. A part ages with the work of the machine, a whole machine life being the vehicle lifespan of the settings: in normal use a machine breaks down about eleven times over that life, a little more often as it ages. Only the battery ages with the calendar instead. Abuse ages the parts it strains far faster, so they fail sooner. The part that fails is the one the machine has worn: a chassis that braked heavy trailers loses its brakes, one driven against the parking brake its parking brake, one that ran into obstacles its wheel bearings or its steering linkage, and electrics worn by shaking fail at the wiring first. A worn starter turns the engine slower and slower, until a cold engine no longer fires; a shorted alternator diode drains the battery at rest; a parking brake that no longer releases fully drags the machine. A failure appears at its first stage, and a part that can fail in several ways fails in one of them, kept until the repair: an alternator by its regulator or by its diodes, a head gasket towards a cylinder, outside or into the oil.

Most breakdowns run through four stages, **Minor**, **Moderate**, **Major**, and **Critical**, each never cheaper to repair than the last: a repair costs the real parts it replaces, more once the fault has damaged others. Progression is context-dependent; some faults only worsen while the machine performs the work that causes them, and every fault worsens faster while the causes that wore its part go on. Left alone, a fault takes about 800 hours of real work, two seasons, from its first sign to its last stage: `6.7 h` on the hour meter at the default `Machine Service Life`, less on a shorter one. Within a stage, its symptoms grow gradually towards those of the next one; the new symptoms of the next stage wait for it. A worn part lights no lamp: the dashboard shows what the machine measures, such as its temperatures, its oil pressure or a clogged filter, and the faults its controllers detect, on a machine that has them. Everything else shows itself through symptoms: lost power, fluctuating RPM, coloured exhaust smoke, knocking, squealing, leaks. Catching a fault there spares the parts it would go on to damage.

A part also shows its wear before it fails. From a third of its life it slowly takes on its symptom, in full at the end of that life: worn piston rings, liners, pistons and valves cost engine power, burn oil into blue smoke, raise fuel consumption and make a cold start harder; a worn turbocharger costs power and burns oil; injectors drink more; a worn clutch slips; a worn hydraulic pump slows the hydraulics; worn brakes brake less; a worn radiator cools less; a sulfated battery holds less and a worn alternator charges less; from two thirds of its life a worn steering linkage lets the steering float. On an electric machine a worn motor costs power and draws more, and corroded wiring leaks current. A symptom several parts share comes from the most worn of them, never from their sum. A new part takes its symptom away, and an engine rebuild renews the whole kit: the top end its valves, guides and head gasket, the bottom end its pistons, rings, liners and bearings as well.

A self-propelled harvester carries its harvesting parts in place of the PTO: the feeder chain, rasp bars, concave, separation, sieves, grain elevators and straw chopper of a combine; the feed rolls, cutterhead, knives, shear bar, crop processor, accelerator and spout of a forage harvester; the shares, cleaning, elevators and hopper of a beet or potato harvester, and the picking, cleaning and conveying parts of cotton, sugarcane, grape, olive and vegetable harvesters, all with their drive belts and bearings. Worn, they lose part of the crop through the yield the game threshes with, slow the harvest, block and stop it for a moment, or take more power; broken, they stop the harvest until the repair. A broken straw chopper stands still and the harvest goes on: the straw drops in a swath where the crop makes one, with or without a mod giving it one, and otherwise falls unchopped, leaving the stubble unshredded; the chopper cannot be switched back on until the repair. The shaft monitor sounds the cab alarm when a part stops or blocks the harvest, and once each time the threshing starts while the straw chopper is broken. A failing metal detector of a forage harvester stops the feed on false alarms, and once dead it stays tripped: the machine no longer harvests until the repair. A blockage only happens while crop feeds the machine. A preventive service renews the worn ones and bills their parts. A combine or a forage harvester also drives its header through a belt, a slip clutch and a driveline with its U-joints: a worn belt squeals and slips, a worn slip clutch slips under normal load, worn U-joints rumble, and once broken the header is no longer driven. A header left standing two weeks, half a game month, seizes its slip clutch, which then no longer protects it: its driveline falls due for greasing, and a blockage before greasing breaks the driveline with a bang; greasing it frees the slip clutch. On a forklift, a forester, a self-propelled mixer and a snow groomer, the loader parts take the name of the mast, the boom, the milling arm or the blade arm they really are.

A methane engine fires its gas with spark plugs. A service changes them when they would pass their interval before the next one, and bills them; left overdue, they misfire under load, then cost power and fuel, and at last make the engine hard or impossible to start.

A damaged steering never loses its lock. A worn linkage gives the wheels play, up to `2.5` degrees: small corrections at the wheel do nothing, every blow of the suspension kicks the wheels inside that play, harder with speed, and a badly worn front end shakes between `25` and `45 km/h`. A bent linkage toes one wheel off, up to `1.2` degrees, and the machine pulls to that side, left or right, settled when the breakdown appears. At the last stage a rod end lets go: one wheel trails on its own, steady at walking pace and fluttering ever harder from `8` to `25 km/h`. The game's helpers, Courseplay, AutoDrive and the steering assist drive on the same wheels and take the same faults. No dashboard lamp warns of any of it: a rod end carries no sensor.

### Reading the smoke

The exhaust plume is a real diagnostic channel, not decoration. Its colour comes from three mixed sources, its density from how bad things are.

| Colour | What it means | Usual causes |
| --- | --- | --- |
| Black | Too much fuel for the available air | A hard pickup before the turbocharger catches up, lugging at low revs, overload, clogged air filter, worn turbocharger, failing injectors, ECU fault |
| Blue | The engine is burning its own oil, and its sump goes down as fast as it smokes | Worn or failed piston rings, liners, pistons, valve guides and seals, leaking turbocharger seals |
| White | Fuel leaving the engine unburnt | Cold engine, failed glow plugs, failing injection or a starving fuel system |

Production year matters as much as condition. With the same fault, an older machine generally smokes more, and a recent one running AdBlue shows almost nothing until something actually breaks. A cold start still shows on a recent machine, briefly, because high injection pressure and glow plugs improved far less than particulate control did.

The plume is drawn as smoke puffs: each one leaves the pipe as a hot jet that slows, widens and thins as it mixes with the air, rises with the heat of the gas, then drifts with the wind and its eddies. A clean plume dissipates at once; a loaded one hangs and takes seconds to clear. It follows the gas the engine actually moves, from a few metres per second at idle to some thirty at full power: under load the plume shoots up before the wind bends it over and carries far more smoke downwind, while an idling engine lets it curl over at the pipe and fade within a metre or two. On a turbocharged machine, black smoke appears whenever the fuel outruns the air: for a moment on a hard pickup while the turbocharger spools up, and for as long as it lasts on an engine held at full load down at low revs. A naturally aspirated engine never shows either, since without boost its air flow follows the engine speed alone.

Cold air adds a white trail that says nothing about the engine. Below about `8 °C`, the water the combustion produces condenses as the gas mixes with the air, more so in damp weather, and evaporates within a metre or two. Unlike unburnt fuel, it lasts as long as the air stays cold, even on a warm and healthy engine.

A hot engine makes the air shimmer above its pipe, with or without smoke. The gas leaves at the temperature of the exhaust line, which the gas itself heats: about `140 °C` at idle, where the shimmer stays at the pipe, up to about `450 °C` at full load, where it runs along the first metres of the jet, and `600 °C` while a particulate filter regenerates. After a cold start the pipe shimmers only once the line has warmed, sooner under load than at idle. Back at idle the hot line keeps the gas hot for a while, and once the engine stops the air goes on shimmering above the pipe while the line cools. A remapped engine runs a hotter gas at full load. Smoke passes in front of the shimmer and covers it where it is thick. The shimmer shows on whatever stands behind the gas, the scenery as the machine itself, not against the sky, and never on what stands in front of the gas. It needs the game's `Shader Quality` on `High` or above.

Leaving a diesel idling also leaves its mark. After `5 minutes` idling on a machine standing still, unburnt carbon starts to build up and darkens the plume, in full `5 minutes` later, sooner on a cold engine. The deposit survives an engine stop and a save, then burns off only once the engine is warm and working, in about `5 minutes` at full load and `10` at half load.

<details>
<summary><strong>Full breakdown list</strong></summary>

| Breakdown | Applies to | Critical effect |
| --- | --- | --- |
| ECU Malfunction | Non-electric, known `2000+` year or AdBlue | Engine cannot be controlled and will not start |
| Corroded Wiring | `2000+` with lights | Lights dead, engine start impossible |
| Battery Sulfation | All | Cranking too weak to start reliably |
| Glow Plug Failure | Diesel | No start below `5 C` |
| Alternator Regulator Failure | All non-electric | No charging, battery reserve only |
| Turbocharger Wear | Engines from `56 kW` (`75 hp`) | Half the engine torque lost; stalling can occur |
| Oil Pump Malfunction | All non-electric | Oil circulation lost, running and starting unsafe |
| Oil Pan Gasket Leak | All non-electric | Too little oil left to run the engine safely |
| Rear Crankshaft Seal Leak | All non-electric | Too little oil left to run the engine safely |
| Valve Train Malfunction | All non-electric | Engine cannot run correctly, may not start |
| Manual Clutch Wear | Manual transmissions | Clutch burnout, vehicle cannot move |
| Synchronizer Malfunction | Manual and synchro-shift | Shifting impossible |
| Powershift Pump Malfunction | Powershift | Transmission stuck in neutral |
| Variable Transmission Wear | Variable-ratio transmissions | Drive transfer becomes unreliable |
| Ratio Control Malfunction | Variable-ratio transmissions | Ratio control and drive transfer become severely restricted |
| CVT Addon Malfunction | Vehicles using CVT Addon | Complete CVT failure, vehicle cannot move |
| Transmission Thermostat Malfunction | CVT | Thermostat stuck at one opening, the oil either overheats or never warms up |
| Transmission Oil Leak | All | Too little oil left to run the transmission safely |
| Hydraulic Pump Malfunction | Vehicles with hydraulic functions | Hydraulic system inoperable |
| Hydraulic Cylinder Internal Leak | Vehicles with a hydraulic lift | Raised loads drop rapidly |
| Hydraulic Hose External Leak | Vehicles with hydraulic connections | Hydraulic performance strongly reduced |
| Hydraulic Filter Clogging | Vehicles with hydraulic functions | Hydraulic functions barely respond |
| Hydraulic Oil Cooler Malfunction | Vehicles with hydraulic functions | Hydraulic work overheats the oil |
| Hydraulic Control Valve Malfunction | Vehicles with a controllable hydraulic function | One hydraulic function becomes erratic or blocked |
| PTO Drive Coupling Wear | Vehicles with a physical PTO output | PTO power can no longer be transmitted |
| PTO Drive Output Bearing Wear | Vehicles with a physical PTO output | PTO operation becomes impossible |
| PTO Engagement Control Malfunction | Vehicles from `1990+` with a physical PTO output | PTO engagement becomes unreliable, then impossible |
| Brake Malfunction | Wheeled | Braking impossible |
| Bearing Wear | Wheeled | Wheel rotation blocked |
| Steering Linkage Wear | Wheeled without tracks | One wheel no longer follows the steering |
| Track Tensioner Malfunction | Tracked | Running gear can seize |
| Thermostat Malfunction | All non-electric | Thermostat stuck at its current opening; engine may overheat or warm up poorly |
| Coolant Leak | All | Safe engine temperature unreachable |
| Fan Clutch Failure | `1992+` non-electric, except motorbikes | Cooling airflow insufficient |
| Fuel Pump Malfunction | All non-electric | No fuel delivered to the engine |
| Fuel Injector Malfunction | All non-electric | Engine will not run correctly, may not start |
| Fuel Filter Clogging | All non-electric | Fuel flow insufficient to run |
| Fuel Line Air Leak | All non-electric | Fuel supply cannot be maintained |
| Electric Motor Bearing Wear | Electric | Motor locked, machine will not start |
| Electric Motor Winding Fault | Electric | Motor stopped |
| Motor Position Sensor Fault | Electric | Motor cannot be controlled and will not start |
| Inverter Malfunction | Electric | No power reaches the motor |
| Voltage Converter Failure | Electric | No charging, auxiliary battery reserve only |
| On-board Charger Failure | Electric | Charging at a station impossible |
| High-voltage Insulation Loss | Electric | Machine refuses to start for safety |
| Traction Battery Cell Fault | Electric | A quarter of the capacity lost, machine stopped |
| High-voltage Contactor Failure | Electric | Traction battery no longer powers the machine |
| Coolant Pump Failure | Electric | Cooling almost lost, the machine overheats quickly |
| Reduction Gear Wear | Electric without a gearbox | Reduction gear locked, vehicle cannot move |

</details>

## Workshop

The workshop offers Inspection, Maintenance, Repair, Overhaul, fluid Top up at the dealer, Tyres and tracks, Repainting, and engine Remapping. By default, work takes in-game time and pauses overnight at the dealer; farm and mobile workshops remain open. Separate settings can make inspections, maintenance and repair, repainting, overhauls, engine remapping, tyres and tracks or fluid top-ups instant. Before you start, the recap quotes the bill line by line, as the maintenance log will keep it: labour, filters with the ones fitted, each part and each fluid with its price. Fluids drawn from your own drums at the farm keep their liters without a price; when the workshop zone does not hold enough of one, the quote says how many liters are missing and the order waits for them. A drum needs no pump for this: the pump only serves to top a machine up by hand.

Prices combine estimated labour, parts and required fluids for the machine's size. A maintenance done in your own farm workshop bills no labour: you service the machine yourself and pay its filters, with the fluids taken from your containers; repairs, inspections and overhauls bill their parts and a quarter of the dealer's labour there, the wage of a farm hand. The mobile workshop bills the dealer's prices and a call-out worth `1.2 h` of labour for each job. Repair labour is the time of each selected operation, sized to the machine; faults that open the same organ, such as pistons and liners or two gearbox clutches, share its opening and are counted once. A part two faults of the same order break is billed once; the cover of a single part pays that part, not what its fault broke beside it. An overhaul costs every part it renews and its labour, fluids aside, never more than the machine new; a powershift gearbox counts as a whole rebuilt unit. A job longer than one opening day keeps its whole bill but not its whole wait: the first day counts in full, and the rest follows the days per month of the game, so that a long overhaul takes about the same share of a month whatever the setting. Economic Difficulty scales costs like the game's wages. Maintenance spacing controls hourly service deadlines independently of the price.

- **Inspection**: the three types side by side, each with its price and duration: `3.5 h` of labour for a `Standard` on a 160 hp tractor, `30 min` for a `Visual`, `5 h 45` for a `Complete`, less on a smaller machine. `Visual` looks the machine over and runs it: it finds every active mechanical fault, none of the faults a diagnostic tool reads (calculators, wiring, high voltage), and leaves no report. `Standard` also reads the fault codes, finds every active fault and rates the condition in words. `Complete` also finds the faults that have not shown yet, a defective repair part or a temporary repair, reports a defective filter, gives exact figures and assesses the failure risk of each system against that of the same system new: `Low` under one and a half times, `Moderate` under twice, `High` beyond. After the breakdowns it lists up to three worn parts, the riskiest first, each with its risk against a new part and what renews it: the adjustment of a service, or its replacement by a repair or an overhaul. The corner of the table gives the age of the last report. The figures of a `Complete` inspection stay on screen after a `Standard` inspection or a maintenance, for as long as that report still describes the machine; a maintenance only renews the Service it measured. A maintenance identifies only what a mechanic sees or checks while servicing: a fault whose symptom the pre-use check shows, the belts, the lights, the clogged filters, a sulphated battery, the steering linkage and the hydraulic quick couplers, and at its last level the valves, injectors, thermostat and harvest organs it adjusts. It also identifies the electrical faults of a machine without an electronic control unit, and the electronic faults of a machine with one where the workshop reads its fault codes: always at the dealer, at the farm and by the mobile workshop by default only with a Diagnostic Trolley carrying the tool in the workshop area. A fault hidden inside the engine, the gearbox, the axles, the pumps, the clutches or the brakes needs an inspection, or the diagnostic tool when it reads its code. In the Mechanical Dashboard, each system of the `Condition` card unfolds on its parts as the last `Complete` inspection measured them, the `Failed` and `Worn` ones first; a part the workshop has fitted since says `Part replaced`, without a figure until the next inspection; a part that reading does not hold says `Not measured`.
- **Maintenance**: each level is named after its interval in hours on the machine, for example `10 h service`, `30 h service` and `40 h service` on a recent one. Under its name, each column says how often it comes back: at every service, 1 service in 3, 1 service in 4. The first changes the engine oil, tops up the other fluids and cleans the air filter while leaving its embedded wear. The second changes all present oils and the air filter, and tops up coolant. The last changes the engine oil, the coolant and the air filter, and the gearbox and hydraulic oils only when they fall due nearer this service than the next one, topping them up otherwise; it adjusts the valve clearance and checks the injectors and the thermostat: on a combustion machine a worn valve train is set right; injectors and thermostats fail at random at any age, which no check prevents, and no other part is touched. The existing radiator cleaning and lubrication are retained. Each fluid follows its own hourly and calendar limits, whichever comes first. The workshop recommends the lightest service covering the due changes, and the changes falling due nearer that service than the next one, so an oil is not changed again a few hours later. The time left is given in the limit the machine reaches first at its own pace, its hours since new over its age: a machine left in the shed ends up counted in months. The fleet menu marks a service as due soon over the last fifth of the time between two services, `3 h` out of `15` or `2 months` out of `12`. A service lighter than the recommended one leaves the rest to do. The last maintenance shown is the last maintenance done, or an overhaul that changed an oil. Only completed fluid replacements restart their deadlines; top-ups and lighter services leave other deadlines unchanged. Maintenance spacing remains freely adjustable, independently of mechanical lifespan. It sets the engine oil interval of a recent machine, on a 500-hour reference. Every oil and the coolant follow the year of the machine, each change falling on an engine oil change. At a 10 h setting, engine oil, gearbox and hydraulic oils, then coolant come back every 10, 30 and 40 h from 2010, 8, 24 and 40 h from 2000 to 2009, 5, 20 and 40 h from 1980 to 1999, 4, 20 and 24 h from 1960 to 1979, 2, 20 and 24 h before 1960. The hours shown are rounded to the whole hour, the deadline is not. Calendar limits stay unchanged. The bill retains labour, filters, fluid volumes and part quality.
- **Repair**: `Temporary` suppresses the symptoms without fixing the fault, in at most `48 min` of labour on a 160 hp tractor, and fits no part: the part stays worn, and the fault returns after `10` to `60 minutes` of engine running at the default `Machine Service Life`, enough to finish a job or drive home. `Standard` replaces the failed part and what its fault damaged, as a dealer bills it: late piston rings have scored their liners, so the cylinder kits and the head gasket go with them. `Advanced` also rebuilds what the repair opens, the whole engine or the cylinder head, and replaces the worn parts of the same system, at the price and the labour of those parts, work done together counted once; it is greyed out when it would replace nothing more than `Standard`. A part is worn once it is older than the age by which one part of its kind in ten has failed and its risk of failing has doubled since it was new: in normal use the bearings, the valve train and the steering linkage get there within the life of the machine, the clutch, the brakes and the turbocharger only when driven hard. The work order sets the three methods side by side, as the maintenance levels: price, duration and what each one does to the fault, its part and the parts beside it. An overloaded particulate filter gets a service regeneration, which the mobile and personal workshops do by default only with a Diagnostic Trolley carrying the tool in the workshop area, and which you can run yourself from the Maintenance tile of the engine controller in the tool; a filter full of ash is removed and cleaned, which the mobile workshop does not do by default. Both are `Standard` work, billed as their labour and, where due, a workshop flat rate, with no part quality to choose, and a cleaned or new filter holds no soot: while the filter is full of ash or failed, its cleaning or replacement takes the soot with it, at no extra charge.

The quote is the same on the Diagnostic and Estimate, Procedures and Technical Record pages: each fault, maintenance level or fluid with its amount, then its labour and its hours, its parts and their quality, each part on its own line, and the warranty that pays it with what it covers: labour and parts for a dealer-fitted original part or the factory warranty, the part alone for a used part, the extra mobile labour still due. The price comes below the quote. A flat rate (inspection, overhaul, repaint, remap) describes its work the same way: its labour and its hours, then what it covers, as the table of the order says. With nothing to order, the block keeps its place and says what to do: choose a procedure from the list. The diagnostic prices the faults picked for a Standard repair with original parts, names the warranty that pays a fault on its row, and lists the three worn parts most at risk found by the last complete inspection. A worn part is picked there like a fault for a preventive replacement: the repair replaces it at its part price and labour, in the quality chosen, even with no fault to repair (no `Temporary` then, there is nothing to get going); an `Advanced` repair already replaces the worn parts of the system of its fault.
- **Warranty**: a fault under warranty is repaired by the dealer as a Standard repair with original parts, free with its required fluids, for 24 months or the hour limit, whichever comes first; the order then offers no other method or part quality. A new machine can be bought with 36- or 48-month cover; the shop shows the hour-meter limit and the price for the selected configuration. Dealer repairs are free; the mobile workshop still bills its call-out. Farm workshop repairs are not covered. A dealer-fitted replacement part is covered for 12 months. A fault is refused on its own, the other faults remaining eligible, when it occurs with the service of its system more than 30% past its interval, where the delay starts wearing it, or with overdue greasing for a greased part, or on a part worn by misuse: a hard impact; heat once the red coolant lamp or the gearbox warning is on; a part broken by overheating, low oil, the starter held too long or a PTO shaft past its angle; a tank run dry, while running on the reserve stays covered; driving with the parking brake on; a PTO engaged at high revs; a header engaged with the engine revved up; stones taken in by a harvester; diff lock or 4WD chosen by hand on hard ground, while AUTO and permanent 4WD stay covered; wear behind a clogged filter; a trailer past the towing limit. A fault on a part fitted aftermarket or used is refused too, a used part keeping its 3-month breaker warranty. Cold running, wheel slip, lugging and heavy lifting are normal work and stay covered. A new original part is clean again. The repair quote and the recorded invoice show coverage and what you pay. A remapped engine has lost its warranty for good.
- **Engine remapping**: the dealer remaps with the manufacturer's software, up to the power of the strongest engine of the same machine in the shop and never beyond; it refuses the strongest engine. A tuner remaps at your farm workshop or through the mobile workshop. The tuner's gain depends on the engine's place among those of its machine in the shop: 20% for the weakest, 10% for the strongest, in proportion between them, 10% on a machine with a single engine. The order shows the maximum power and torque before and after, the gain, and the stock and remapped power and torque curves over the engine speed. It costs what a tuner charges, 1,000 at 160 hp and more for a larger engine, scaled by Economic Difficulty, the same at the dealer, and takes 3 hours, after a confirmation. The extra power costs fuel in proportion; heat and wear read the load against the stock torque, and overload only starts beyond the strongest engine of the same range. The factory warranty, its extension and the cover of fitted parts are lost for good, at the dealer as with the tuner. Each workshop puts back its own remap in 1 hour: the tuner free for the 12 months after the remap and 80 afterwards, the dealer for 80, without giving the warranty back. Fitting another engine through the game's Customize screen comes with its stock software.
- **Top up**: at the dealer, fills whatever fluid the machine is missing, for the price of the fluids alone. Quick, and the button disappears once everything is full. On the farm, top up with your own fluid cans.
- **Overhaul**: makes the systems you pick, under `Your choice`, or the `Whole machine` as new. Every part it covers is replaced by a new original one, back to `100%`, and the breakdowns of those systems go with them, identified or not, at no extra cost. Each system picked also gets its oil and filters changed, the electrical system its spark plugs, and the `Whole machine` every fluid, filter and spark plug, which restarts their deadlines; the particulate filter is cleaned with the fuel system. At the dealer, each part fitted gets its 12 months of warranty. A system made new starts a fresh wear history: the report's causes of wear, and the buyer judging how the machine was kept, no longer count its past. A system already as new, with no breakdown, is greyed; with the whole machine as new, the order says so. Each card gives the price of its system; the quote lists each system with its price and hours, then the fluids. The work order shows the condition of the last report in its corner and leaves a report with figures. A system's price is that of every part and of its repair hours, a common opening counted once, never more in all than buying the machine new. Replacing only what is worn or broken is the job of a `Repair`.
- **Repainting**: `Touch-Ups` repair minor paint damage without changing colours. `Full Repaint` renews the finish and lets you keep the current colours or choose from the vehicle's own configurable colours, including compatible added configurations. Touch-ups are done on the farm or at the dealer up to `30%` paint damage, a full repaint at the dealer only. The work order sets both side by side under the paint damage of the machine, and says why one cannot be done where you are. On a machine you own, colours change only through a full repaint: the game's `Customize` screen keeps its other options. Buying a machine in another colour than the one already selected, metallic or not, costs a full repaint.

A fault has to be identified before the workshop repairs it. The dashboard, noises, smoke and the pre-use check show symptoms; an inspection identifies the fault, a maintenance only what it sees or checks, and a fault that reaches its last stage shows itself. The workshop says so: a warning light lit by a fault not yet identified is written in orange, and a `Repair` or an `Overhaul` with nothing to do stays open and says why: no fault identified, none ticked, or a machine already as new.

Maintenance and repair let you pick part quality between `Used`, `Aftermarket` and `Original`, each on a card showing the price of the order and its gap with original parts. Used and aftermarket parts are sometimes defective, 6% and 3% of the time: a defective repair part brings the same fault back within the season, after `1.1` to `3.3 h` of engine running at the default `Machine Service Life`.

On a repair, each card describes the part bought. `Part wear` is 0% for a new part and, for a used one, the wear of the machine it was taken from, `Taken from a machine with 85 h` on a life of 100 h giving 85%; with several faults, the most worn part. A used part keeps that wear and fails as early as it says. Under it come where the part comes from, its warranty (3 months on a used part, labour excluded, except engine parts from machines past half their life; 12 months on an original part fitted by the dealer) and, while the factory warranty runs, whether the part keeps it: an original part does, an aftermarket or used part leaves it. A fault the warranty covers is repaired with original parts whatever the card. The quote lists under each fault every other part its repair replaces: the kit renewed with it, such as the whole bottom end for piston rings, and on an `Advanced` repair the worn parts of the same system.

On a maintenance, each card says how often a filter of its quality is defective: `Economy` more often, `Aftermarket` sometimes, `Original` never. A defective consumable is one of the filters with a bypass that the maintenance changed, hydraulic or transmission: it lets dirt through, and the circuit it protects wears as if its filter were bypassed until that filter is changed, by the next maintenance, the repair of its clogging or an overhaul of its system. A filter defective from the workshop gives no warning, so the wear it causes does not void the warranty. A `Complete` inspection can reveal defective repair parts and reports a defective filter.

## Pre-Use Care

The oils, coolants, grease cartridges and hand tools of RMS are all in the shop's `Maintenance` category, among the Objects; the Diagnostic Trolley and the compressor are also in **Construction > Buildings > Tools**.

- **Pre-use check**: hold `R` near a vehicle for a go or no go verdict. The machine stands on a ring of light, one segment per point checked: green in order, orange to watch, red to settle now, each with its sentence beside it, the red ones first. Under it, the four fluid levels, radiator and air filter fouling, the lug left on every tyre and track, the grease points greased out of all with a gauge of one segment per point, and the greased pin of the fleet page with the next greasing or its delay under it. One segment stands for the faults you can see walking around the machine, engine stopped and hood open: a leak, a cracked or broken belt, a hanging track, a broken fan blade, worn chopper knives or lifting shares, a holed spout. A visible fault at its last stage turns the verdict to no go, as a warning only, save for the few a machine can work with, such as an emptied cab damper or a broken straw chopper. What cannot be seen, such as worn brakes, play in the steering or a tired bearing, is felt, heard, lit on the dashboard or found by the workshop. Takes seconds, works anywhere. When a symptom comes from a fault the workshop has not identified yet, the check says that an inspection or a maintenance identifies it.
- **Trailers and implements**: hold `R` near one, with or without wheels, for the same check: a verdict, the grease points due at each interval, its condition, how fast it wears and its tyres. A header left standing until its slip clutch seized says so.
- **Fluids**: engine oil, coolant, transmission oil and hydraulic fluid each have a level, read against the minimum mark of their gauge. Engine oil is burnt off with the work done, faster under load and much faster as the engine wears, at the rates measured on real diesels: a healthy engine worked hard reaches its minimum mark late in its service interval and takes a litre or two, a worn one asks for oil many times per interval. Engine oil also drops through a leaking oil pan gasket or rear crankshaft seal, the other three only through a leak. A shortage of coolant or transmission/hydraulic oil progressively weakens the cooling of its circuit as the level falls; check the gauges and top up before sustained heavy work. Every level gauge reads like a dipstick: the stretch between its MIN and MAX marks is hatched, a level under the MIN mark turns orange, and a level that falls below the gauge only shows its end, red from half the circuit. Under the MIN mark, the lower the level, the more easily the pump of the engine, the gearbox or the hydraulics draws air on a slope: just under the mark past `30°`, at half the circuit on a `12°` field slope, on level ground from `30%`; at the MIN mark or above it never does, whatever the slope. While it does, the oil pressure light lights, the gearbox and hydraulic pumps whine and the hydraulics run at half speed; each minute of air drawn by the gearbox or the hydraulic pump, summed until the pump is replaced, takes it a stage further. An engine without oil pressure, its time summed until the crankshaft bearings are replaced, holds out `30 s`, knocks from `1 min 10` and seizes at `3 min 30`. The pre-use check names each fluid under its MIN mark and says not to work the machine from half the circuit. The dealer's `Top up` service fills what is missing for the price of the fluids, maintenance and overhaul replace the fluids covered by the selected procedure, and a repair puts back what the fault it fixed had let out.
- **Engine oils**: each engine oil says in the shop which machines it serves. An engine on AdBlue or with a particulate filter needs an oil made for them: Motorex Farmer Pro, Motul AGRI TEKNO LA and FUCHS Agrifarm MOT X-LA. Motorex Farmer UNI 15W/40, Motul AGRI TEKNO 15W-40 and FUCHS Agrifarm MOT 15W-40 serve the machines without them and cost less. Poured into an engine that needs the other kind, an oil asks first, then brings its oil change up to twice as early, in proportion to the litres of it in the sump. The winter grade counts while the engine is cold: a 10W-40 reaches the parts sooner and wears a cold engine less than a 15W-40, `21%` less up to `18 °C` of coolant, and no more from `50 °C`; the two mix by the litre, and the shop says a 15W-40 is to avoid below `-10 °C`. Oil ages with the fuel the engine burns: about `2.8` times as fast at full load as at the average load of a farm tractor, hardly at idle. As it ages it thins, by `15%` at most, which lowers the oil pressure of a hot engine, and past `1.3` intervals of that age it wears the engine: a machine that works hard is better changed before its hours are up. The service reminder stays in hours. Every particulate filter also fills with the ash its oil leaves, which no regeneration burns: regenerations come more often as it builds, and after about 46 hours the full filter holds the engine back until the workshop removes and cleans it. An unsuited oil leaves half again as much ash, and the warranty refuses that cleaning. A workshop oil change puts the right oil back; at the farm, the workshop only takes an oil the machine can run on, and the quote says when the zone lacks it.
- **Fluid cans**: the game's fill displays identify each product and show its remaining litres. A 5 L can or a 20 L jerrican is carried like any object with the left click, which sets it down where you want. `R` takes it in hand to pour: aim at a machine within `4 m` and hold the left click. The can tops up the circuit made for its fluid first, and the gauge shows the level rising towards its MAX mark. Release the click to stop, and press `R` again to carry the can like any object. The `R` key can be changed in the controls. Switching hand tool or climbing into a machine sets it down for you.
- **Drum pump**: a drum, of 200 L at Motorex, 205 L at FUCHS or 208 L at Motul, bought alone or two to a pallet, stays on its pallet and delivers through a battery drum pump. On a pallet of two, each drum takes its own pump and keeps its own liters, and you act on the drum you aim at. Pump in hand, aim at a drum and click to fit it on the bung; with empty hands, a click on the drum takes the pump back. `R` on a fitted drum takes the nozzle at the end of its `4 m` hose, and `R` again hangs it up. Bring the drum within `4 m` of the machine, aim at the machine and hold the click, as with a can: the pump runs at `1 L/s` for as long as you hold it and stops by itself at the MAX mark. The hose, clear and tinted by its product, hangs from the pump to the ground, follows the nozzle around the drum, the wheels and the machine, and travels with a drum you carry, lying in front of the wall you put it down against. Its length is counted straight and around the wheels, not around a wall, where the nozzle may be hung up sooner: from `3 m` a warning tells how far it still reaches, as the game does for its pressure washer, and past `4 m` the nozzle is hung up. A drum pumped empty stays until its pump is taken off; a pallet of two stays until both drums are empty and without a pump.
- **AdBlue**: TotalEnergies AdBlue comes in a 10 L can, a 208 L drum bought alone or two to a pallet, and a 1,000 L tank. It goes into the AdBlue tank of the machines that have one, and nowhere else: aimed at a machine without one, the can says so, and no oil ever goes into the AdBlue tank. The 10 L can is carried and poured like an oil can; the drum and the tank deliver through the same battery drum pump as the oils, fitted on the drum's bung or on the tank's cap, and the pour panel reads the AdBlue tank from empty to full. The containers carry the TotalEnergies ClearNOx label. Each machine burns it with its diesel, and filling up with diesel no longer fills it: on a machine RMS follows, only AdBlue does. Its gauge stands beside the fuel on the speedometer, which widens to the left for it, under its lamp: steady orange below `10%`, then flashing faster and faster near empty. On foot, the machine's information lists its AdBlue under its diesel. From Stage IV engines (2013 from 130 kW, 2014 from 56 kW), the engine loses a quarter of its torque below `2.5%` and, once empty, half of it and 40% of its revs; it still starts and runs, so you can drive to the AdBlue. A message at the centre of the screen tells the driver when the engine loses power, and again once the tank is empty. An older engine only warns. The engine gets its power back as soon as the tank is above `2.5%` again. The diagnostic laptop reads the low tank as the code `SPN 1761`. A helper paid to buy his fuel also pays for his AdBlue, at the game's price times 1.5.
- **Putting containers away**: cans and drums go into a `Bale & Pallet Storage` like any pallet, as long as the building accepts their product. Its list names each container with the liters left in it out of what it holds, drum by drum on a pallet of two, and says when a pump is fitted. Each one comes back out as it went in: same format, same liters, pump still fitted.
- **Wrong fluid**: watch what you hold. When the circuit made for its fluid is full, a can or the nozzle of a drum offers the circuit that is short instead. Manually transferring an incompatible product contaminates only the selected circuit, and the pour gauge says `Incompatible Fluid` for as long as it runs. Depending on the proportion in the mixture, system wear can rise to three times its normal rate, heat can increase, and contaminated hydraulic fluid can slow hydraulic functions by up to `25%`. The transfer requires explicit confirmation, which says what the wrong fluid harms on that circuit, and only a complete fluid replacement clears the contamination. Workshop procedures only reserve compatible products.
- **Air Blower**: it blows on the air of a hose, the same as the one of the inflation kit, that you plug and take off the same way on the red brake head of a tractor, engine running, or on the compressor. Hold the left click at a machine to clear the dust from its cooling pack and its air filter, a fully clogged radiator in `10` seconds. It draws `160 l/min`: a radiator takes the tank of the compressor from `10` to `9.9 bar`. Blowing an air filter out only recovers part of it, since what is embedded in the media stays until the workshop replaces it, from the second maintenance level up. Washing the vehicle exterior does not clear either component. Their clogging speed follows the game's dirt speed independently of the RMS service interval.
- **Grease Gun and cartridges**: the SKF grease gun empties SKF grease cartridges, bought one at a time or up to twelve in a carton. Each machine has its own grease points, counted in the days it worked, however long, a day of work standing for 10 hours: the points it greases every 10 hours or daily come due each worked day, those of every 50 hours every 5 worked days, those of every 100 hours every 10. A machine counts its day only when it really works: its threshing or other organs turned on, its arm or hydraulics moving, what it carries at work, or, for a machine without organs of its own such as a tractor, towing a trailer; driving alone or idling counts nothing. Implements have the grease points of their kind too: a mower, a plough or a baler over the days it worked, counted only while the implement itself works, never while it is only carried on the road; a trailer every few months of the calendar; a bale wrapper after the bales it drops; an implement driven by the PTO adds its shaft, while a grain header greases its own driveline, 3 points every 50 hours, and a windrower header, driven by hydraulics, has none. Points fall due together at the change of day, ready for one round of greasing in the morning. An implement greases only the parts it has: a loader tool each arm its cylinder moves, a pallet fork whose tines only slide apart none; a trailer the chassis it rolls on, a brake per wheel and the rocker of a tandem, a three-way tipper its sides and locks too, a container on a hook or a body on a carrier only its own parts; a disc harrow, sprayer or spreader takes the trailed plan on its own wheels behind a drawbar, the mounted plan on the three-point hitch. Size and build count too: a small square baler has fewer points than a big one, a rotary rake greases each rotor, a belt merger its pick-ups, a tedder each rotor, a butterfly mower two mowing units, a wide cultivator or disc harrow its folding wings, a roller, a header or a potato harvester the points of its size. Weights and pallets have none. Gun in hand, face a cartridge or a carton within reach and press `R`, the key that takes a can, to load the gun once it is empty; then aim at the machine: each click greases one point with the stroke of the pump, holding the click carries on to the next, and a machine already greased takes nothing. Gun in hand, a display at the bottom of the screen shows the grease left in the cartridge, in millilitres; aimed at a machine, it shows the points greased out of all those of the machine, as the fleet page and the pre-use check count them, one segment per point lit at each stroke, and whether the greasing is due, late or up to date. In multiplayer, the machines of other farms can be greased too. One cartridge greases `304` points. Points are late once a day of work has passed without greasing them, and the machine wears faster as their grease runs out, in proportion to the points left late: with all its points a whole interval late, twice as fast, four times two intervals late, up to 26 times once every joint is dry; a few points left late wear it only a little faster. A daily point left for a worked day is a whole interval late; a workshop maintenance greases a machine, a workshop repair an implement. Standing next to a machine or implement, its information shows the points due, in the warning style once they are late, or what is left before the next greasing.
- **Tyre inflation kit**: you plug its blue hose yourself, one hose to an outlet. Kit in hand, stand within `3 m` of the red brake head of a tractor with air brakes, or of the outlet of the compressor, look at it and click: `Connect the hose`. The same click there takes it off. The hose hangs from the head, lies on the ground around the wheels and follows your hand for `10 m`, then comes off. Look at a tyre and click: the left click opens the valve to inflate it, the right click to deflate it, and the same click closes it. Nothing to hold, and nothing stops at the right pressure: you close the valve yourself, and a tyre you forget goes up to `3.5 bar` or down to nothing. While the air flows, the gauge is wrong, a little too high on the way up and next to nothing on the way down: close the valve to read the pressure, which the gauge and the card then keep until you walk away or look at another tyre. On the air of a tractor, engine running, a 650/65 R38 goes from `0.8` to `1.4 bar` in two minutes. Letting air out needs no hose. The card of the wheel gives the same figure as the gauge in your hand, whose needle stops at `4 bar`: past that, the card alone tells the pressure and the kit does not let the air out either, its gauge would not stand it. Its limiter lets less and less air through from `3 bar` and closes at `3.5 bar`, like the real one: tyres that need more, those of trucks and of some trailers, take the inflation gun or the workshop.
- **Tyre inflation gun**: `53 €`, a Lacmé with a trigger and a gauge from `0` to `12 bar`, for every tyre, those of trucks included. Its hose is the one of the inflation kit, plugged and taken off the same way. Look at a tyre and hold the left click to inflate it or the right click to deflate it, as fast as with the kit, whose limiter slows it down past `3 bar`; let go of the trigger to stop and read the pressure. It has no limiter and nothing stops at the right pressure. On the red brake head of a tractor or a truck, engine running, it goes up to `8.1 bar`; on the compressor, never past the pressure of the tank, slower and slower as the tyre gets near it. Once both are the same, a message says so. The motor of the compressor only starts again under `8 bar`: the last tenths of a truck tyre may be left to the workshop.
- **Compressor 200 l**: `995 €` in the shop, where it waits once bought, or in **Construction > Buildings > Tools**, where you place it yourself. Pushed by hand on its wheels. Its tank stands at `10 bar`, its motor starts again under `8 bar`, and it fills a tyre faster than a tractor. The inflation kit or the inflation gun, one at a time, goes in its left tool holder, the short hose of the gun wound on the disc at the end of the tank, and the Air Blower in the right one: when you come near, the green outline of each empty one shows where the tool in your hand goes.
- **Tyre plug kit**: ten plugs. Look at a tyre with a hole in its tread and hold the left click for ten seconds: the hole is closed without taking the wheel off, then the tyre is inflated. It is a temporary repair, and the check and the workshop say so until the tyre is repaired. A cut, a tyre that rolled flat or one at its age limit cannot be plugged.
- **Aiming a hand tool**: point it directly at the machine within `5 m`.

## Reliability and Workshop Access

Original reliability is shown consistently as `Average`, `Fair`, `Good` or `Very good`. It differs between brands as tractor owners rate them: `Very good` for the three they rate best, `Good` above the average, `Fair` for the average or a brand they do not rate, `Average` below it. It affects mechanical wear once; it does not extend an oil change interval or guarantee freedom from breakdowns. Current mechanical condition and maintenance needs remain separate.

`Ease of maintenance` is shown as `Easy`, `Average` or `Demanding` in the shop, fleet, workshop and report. It says what your farm repairs on its own: `Easy` for a machine without a controller, whose inspections and wiring need no diagnostic tool; `Average` for a machine with a controller, whose electronics need the Diagnostic Trolley's tool in the workshop area or the dealer; `Demanding` for an electric, whose high-voltage work only the dealer does by default. In the shop it follows the selected engine. Each job takes its own time whatever the gearbox; the quote gives the actual price and wait for the selected work.

Mobile workshops allow maintenance and every inspection; on a machine with an electronic control unit, Standard and Complete inspections and electronic repairs need a Diagnostic Trolley carrying the tool in the workshop area, and without it their maintenance reads no fault code. They do no repainting: picking it there says the dealer does it. Heavy repairs and overhauls require a farm workshop or the dealer. High-voltage work, repair or overhaul of a system that carries it, is left to the dealer, which has a qualified technician. Turning `Equipment Limits Workshops` off in the settings lifts these limits, repainting aside. A blocked selection explains why and is refused without silently removing selected work. Instant options change the wait only.

The three service choices show their covered changes and applicable intervals. `Estimated schedule` reminds that these intervals are RMS approximations, the same for every machine.

Vehicles also age: production year affects how much the machine smokes and which breakdowns can occur.

The `Exhaust Smoke` setting turns the model on or off in each player's own game: any player can change it, for every machine they see, and the other players keep their own choice. Turning it off brings back the game's own exhaust.

## Buying Used

A used offer is priced at what its machine will be worth to you, in average condition for its age and hours, plus the shop's 10 % margin. A neglected machine costs as much as a careful one: read how it was looked after before you pay.

A used machine arrives with the life its previous owner gave it, and the shop shows how they looked after it. With `Careful maintenance`, its parts are worn by its hours alone and each part that failed was replaced; with `Irregular maintenance`, they are worn a little more, from skipped blow-outs and greasing; with `Neglected maintenance`, its services were done after two intervals and it comes with worn parts and the breakdowns of the hours since its last service, left unrepaired. Its reports count the wear it took under that owner.

In multiplayer, a machine a player sells can come back among the used machines. The shop then judges how it was maintained: the wear late services and late greasing added to its normal wear. Its faults and hard work do not count there, they lower its price. A machine bought neglected keeps that past when it is sold again.

Run an `Inspection` before the machine sees any work. `Standard` checks for active faults, electronic ones included; `Complete` also checks for hidden faults and defective repair parts and gives the exact condition of every system, but can still miss a fault. Skipping that step is how a bargain becomes a breakdown in the middle of a field.

A machine sells for what a buyer pays for an average one of its age and hours: the hours it has run count as the years it takes a machine to run them, a harvester living 1,500 to 4,000 hours of work where a tractor lives 12,000. An old model, sold in the shop for far less than a new machine of its kind and power, has already lost most of its value: it goes on losing it slowly, from that price. Worn paint takes nothing off, and a repaint adds nothing. The buyer then takes off the repairs its faults need and what bringing the parts its owner let wear back to an average machine's costs, never more than a full overhaul; parts in better shape add nothing, so an overhaul just before selling never pays for itself. Late in life, a big repair can cost more than the machine is worth, and replacing it becomes the better deal.

## Leasing

A leased machine wears and breaks down like one you own, and its daily care is yours: fluid top-ups, grease, air filter cleaning and the pre-use check.

Its maintenance is included in the lease, as a rental company has the dealer service its machines: the dealer, or the mobile workshop on the farm, services it free of charge, fluids included. Serviced in your farm workshop, it costs the filters and your own fluids, like any machine. Repairs, inspections, overhauls and repainting are yours to pay.

Returning it charges what the lease does not cover: a maintenance left overdue at the dealer's price, every active breakdown and the parts it damaged at the dealer's repair price, tyres worn past half their lug, and washing in proportion to the dirt. The return window lists each charge before you confirm. With Extended Leasing installed, that mod charges the washing and refunds the deposit; the return window shows the deposit refunded and counts it in its total.

## Dashboard

Left of the speed dial, RMS shows the dashboard of the machine's age and equipment. Each lamp is there from the year dashboards got it: the battery and coolant lamps from `1950`, the service lamp from `1970`, the brake lamp from `1980`, the engine, gearbox oil and warning lamps from `1990`, the gearbox oil lamp from `1969` on a gearbox that shifts every gear under load, a car having none; the oil lamp on every engine, the glow lamp on a diesel, the particulate filter and reversible fan lamps only with them. The coolant lamp lights red for the engine temperature, from `99 °C`, and from `1981` orange when the coolant falls to the minimum of the expansion tank, `11%` of the circuit lost. A leak changes nothing to the cooling until the tank is empty; beyond it the engine runs short of coolant and heats under load. The engine lamp lights while the air filter is clogged past `50%`, and for the faults an engine controller detects. The brake lamp lights red when the brake pedal goes soft, and stays steady. The oil lamp follows the engine oil pressure: a healthy engine holds `345 kPa` cold and about `210 kPa` at idle once hot, more as it revs. Worn crankshaft bearings or a failing oil pump lower it, so the lamp first lights at a hot idle and goes out as the engine revs, then stays lit at every speed. Without an engine controller the lamp is a pressure switch at `49 kPa`; with one, it lights under `150 kPa` at idle, rising to `250 kPa` at twice the idle speed, once the drop has lasted `2 s`.

- **A machine with controllers** (one with an engine controller, which uses AdBlue or was built from `2000`, the year a machine of unknown year counts for, an electric, or a tractor built from `1996` with a variable gearbox), cars and trucks apart, reads its figures on a screen, lit with the gauges from the ignition on: the hours run toward the next service out of the interval of the machine, then `Due` once it is, by its hours or by its date, the voltage and the gearbox oil temperature, each figure in the colour of its lamp once lit. The coolant temperature reads in the bulb at the foot of the water gauge, and a power gauge on the right of the dial shows the engine load (see Engine Load), its segments and its figure together, refreshed four times a second, all amber while the engine is overloaded; the speedometer widens to the left to make room for it. The power gauge reaches the same height as the water gauge. The drivetrain card shows the rated speed of the PTO or header drive. The symbol turns green when the drive runs. A dash means the speed is unavailable. The card also shows the drive mode and wheel slip where fitted. An electric watches the oil of its reducer with a lamp, without a figure.
- **Its controllers light a lamp for the faults they detect.** A gearbox fault turns the gearbox oil lamp into a gear with an exclamation mark; a PTO, front-wheel drive or diff lock fault turns its own symbol orange or red; the others light their lamp or the warning triangle. As a fault appears, its lamp blinks with a beep, the brake lamp staying steady, and the triangle flashes with it. A PTO that drops out, will not engage, will not turn or will not release, a gearbox that slips or misses a gear, and a remote valve that does not follow light their lamp from the moment it happens until the engine stops; a dead sensor or solenoid lights it again at every start.
- **Recent machines carry a controller for each function.** A large tractor built from 2003 and a tractor whose engine is Stage IV or V add Brakes, Front Axle Suspension, Steering, Lighting and Armrest controllers, a harvester of the same generation Steering and Lighting; a tractor with an ISOBUS socket adds an ISOBUS controller; a harvester a Header Control, and a forage harvester a Metal Detector. Each watches its own parts: a trailer brake valve that no longer builds its pressure lights the brake lamp orange; an automatic park brake whose control has failed no longer applies itself, though it still applies by hand; a failed front axle height sensor locks the suspension, which then rides like the rear axle, and a leaking suspension cylinder lets the front settle on its stops once the engine stops, and rise again once it runs with the park brake released, then stay down on the move; a failed guidance wheel angle sensor refuses the automatic steering; a failed armrest lever sensor leaves a hydraulic function deaf to its lever; a failed ISOBUS controller keeps an implement plugged in over ISOBUS from starting; a failed header clutch keeps the harvest from starting; a failed auger solenoid keeps the unloading auger folded; a blown bulb is seen as it blows. They light the warning triangle orange, or the brake lamp, and store their code; the scan finds the electronic ones.
- **An older machine, and a car or a truck of any year,** shows its lamps alone, without a figure, beside its water gauge.
- **A cab screen that writes the battery voltage in figures**, from the game or from DashboardLive, shows the voltage of RMS, `24 V` machines included. A needle or a bar keeps its own value, and so does the voltage of a traction battery.

## Engine Load

The engine load is read as an engine controller sends it: what the engine gives, its own friction and accessories included, against all it can give at its speed. It reads about `13%` at idle, `0` when the wheels drive the engine, and `100%` at full load. The power gauge, the cab screens, the fuel, the engine sound, heat and wear follow it.

- **Implements** take the power their work takes. Soil tools pull by their width, depth and speed, faster costing more; seeders, planters and weeders by their width or rows, and their fan takes the power of a seed fan; rotary harrows, mulchers and rollers pull by their roller; rotary harrows and stone pickers turn by their width and speed; mowers, tedders, rakes and mulchers by their width; balers, forage wagons and mixers by what they take in or carry, a square baler at each stroke of its ram, a forage wagon by its size, neither asking more past its full pickup rate; spreaders, manure spreaders and sprayers by what they spread. Hydraulics, bale handlers, wrappers, moving floors and augers, slurry pumps and booms, winches, forestry heads, tree planters, wood chippers and stump grinders keep the game's power. A tractor too small for its implement slows down.
- **`Realistic Implement Effort`**, in the RMS settings, is on by default. Turned off, each implement asks the power set by the game or by its mod: a soil tool pulls the same at any speed once it is moving, and a tractor too weak for a PTO implement may refuse to start it. The change takes effect at once, with the implement attached, and holds for every player of a server, where only an admin can make it. A machine with its own engine keeps the effort of RMS either way, unless it is excluded from RMS.
- **Moving** takes what the wheels are given, plus the drag of the tyres, the gearbox and the axles that the game leaves out, for the machine and what it tows: a loaded trailer shows on flat ground, and a slope down takes it off. Only an engine giving all its torque reads `100%`.
- **Load limit**: at full load, a CVT tractor lets its engine down `4%` under its rated speed, where the engine gives all its torque, before the machine slows. When a running PTO needs a higher engine speed, the engine keeps the PTO speed and the machine slows at once. Without overload, nothing changes.
- **Harvesters**: threshing, the header, unloading and rolling each take their share, rolling with the slip of the driven wheels against an obstacle or in a ditch, never more than the engine has left. While harvesting, the load is the power Realistic Harvesting shows plus the engine's friction, or as RMS computes it from the crop taken in; past full load, which only the crop can ask, the engine pulls down.
- **Overload**: the gauge and its figure turn amber only when the engine is asked more than it gives, or labours at full load under its peak torque speed. Full load alone stays white.

## Temperatures

Work and weather set the temperatures of the engine, the oils and the traction battery. There is nothing to set.

- **Overheating calls for a response.** Watch the warnings, ease the load and look after the cooling system: heat wears the machine.
- **An overheating diesel can lose power.** Where thermal protection is available, engine torque falls by `20%` at `110 °C` and half at `115 °C`; cooling back to `112 °C` returns the engine to the first step, and to `107 °C` to full torque. The warning lamp shows it, beside the coolant lamp lit red; a machine nobody sits in, driven by a helper, tells you once at the top right. The engine never shuts itself down.
- **Warm-up still matters.** Combustion engines and oils warm up sooner with work, but oil generally takes longer. An engine under `55C` wears faster the colder it is, transmission oil under `10C` too, whatever the work; AI workers are spared. High load at suitable engine speed does not by itself count as overload; forcing the engine at full load under the speed of its peak torque wears it and its gearbox.
- **Oil temperature follows the job.** One oil shared by the transmission and the hydraulics has one temperature; separate oils each keep their own. The gearbox oil lamp lights above `105 °C`. A separate hydraulic oil, on Fendt, Valtra and Lindner tractors, lights the warning lamp and shows a message above `82 °C`. On a machine with controllers, the warning lamp also lights when the hydraulic oil falls to its MIN mark, and red when the hydraulic pump no longer delivers.
- **Low fluids weaken cooling.** A clean radiator does not make up for lost coolant or oil: check the levels and top up the circuit that needs it.
- **The fan turns with the engine.** It gives all its air at the engine's rated speed and less below it: a hot engine lugging at low speed, or left at idle, cools less. Combustion machines from before 1992 have a fan bolted on its pulley, with no clutch to fail; from 1992 a viscous clutch drives it, except on motorbikes, and from 2006, or 2003 on a large tractor or a harvester, the engine controller, which lights the engine lamp and stores a code once the clutch wears. The clutch wears while it drives the fan: a machine kept at full cooling wears it sooner.
- **A fouled radiator cools less.** The Air Blower cleans it. A **reversible fan**, a kit offered on every combustion machine, except cars and trucks, in the shop or at the workshop, blows it out from the cab: `Left Alt + 6` reverses the fan for `15` seconds, the radiators getting no cooling air meanwhile, and leaves even a fully clogged radiator clean. The fan also reverses on its own every `20` minutes of running, the factory setting of a real reversible fan control. It does not clean the air filter. On a tractor, a cloud of dust leaves the front of the hood as the fan reverses, as thick as the radiator was dirty, and thins out until the radiator is clean or the reversal ends. Pressing the key again during a reversal does nothing; stopping the engine ends the reversal and its dust at once.
- **A stopped machine cools down with the game's time**, sleep included, and its temperatures are kept in the save.

## Attaching by Hand

Implements are attached and connected as on a real farm, with the attach key of the game (`Q`).

- **Attaching on foot**: three-point implements and front loaders are attached and detached on foot, at the hitch; on a three-point implement the key hooks the lower links, and the top link, where the hitch and the implement both show one, stays stowed on the tractor until you fit it. From the cab, the key answers `Get out to attach the implement.` Trailers, semi-trailers, headers, loader and telehandler tools and hooklift bodies are still attached from the cab, or on foot at their hitch.
- **On the ground**: an implement attached to a hitch that lifts, a three-point linkage or the feeder of a harvester, stays on the ground until you lift it yourself, where the game lifts it at once. A header taken from its trailer is lifted off it as in the game, and so is a folded implement that may not be lowered. An implement that sets the height of its hitch itself, as a butterfly mower does, stays at the height it is attached at, and keeps its height in the savegame, where the game lifts it at each loading.
- **Pictograms**: on foot and within a few metres, each hitch, each coupling, each hose and, for the hose in your hand, each free socket shows the real part in a ring: orange while it is left to do, green once done, white on the one you look at, with its name and the key. The pictogram of a hose stands on its real socket or plug, or within 3 cm of it where they are drawn closer than real ones, all those of a row at the size the tightest leaves; too far to connect, hoses and sockets that stand together show a single one, orange while any is left to do. A coupling hidden behind the machine is not shown, the open frame of a mounted implement without a tank or a hopper left aside, and neither are those of a contract implement or of a machine a worker drives, nor the hitch of an implement delivered attached or of a train wagon, which the game never detaches.
- **Connecting**: once an implement is attached, its top link, its PTO shaft, its hydraulic hoses, its electrical plug, its air lines and its transfer hoses are left to connect, each of them when the tractor has a socket for it. The top link and the PTO shaft are fitted where they are: look at the coupling and hold the key while its ring fills. A hose is carried: press the key on its pictogram on the implement, at its stowed plug where the implement shows one, and it comes into your hand, drawn from the implement to your hand for you and for the players around; then look at a socket of the tractor and hold the key to connect it. To disconnect, hold the key on the socket, the hose comes back into your hand, and press the key on the implement to stow it. Walk away with a hose in your hand and it pulls taut, with the message `The hose is taut. Move closer to the implement.`, then slips out of your hand back to the implement, as it does when you climb into a machine. Connecting and disconnecting are heard at the socket by the players around; taking a hose from the implement and stowing it are silent. A coupling turns green only once it is really joined, the hose on its socket and the shaft on the PTO, and only what is really joined keeps the implement from being detached:
  - **Top link** of a three-point implement, where the hitch and the implement both show one. Left off, the implement is not lifted, by its linkage, by its own height keys or by the linkage of a machine that carries it, and neither folds nor unfolds, with the message `Fit the top link first.`; it can still be lowered. It is taken off with the implement lowered to the ground, else the key answers `Lower the implement to the ground first.`; on an implement the game refuses to lower, as one folded for transport, it comes off where the implement stands.
  - **PTO shaft**, with the engine of the tractor stopped. Left off, the implement does not start, and a harvester does not start threshing with the shaft of its header left off. The one-key sequence that readies the whole hitch is refused as long as one implement of the hitch has its shaft, its hydraulics or its top link off, with the message that names which.
  - **Hydraulics**. Left off, you can neither fold the implement, tip it, turn it over nor move its arms or its pipe, and one without a PTO shaft does not start. An implement that lifts on its own cylinders can neither be lifted nor lowered; the linkage of the tractor still lifts and lowers the others, and an implement that sets the height of its hitch itself keeps its height keys.
  - **Electrical plug**, which carries the ISOBUS cable too, and the camera cable of a tractor that draws one. Left off, the lights and beacons of the implement stay off.
  - **Air lines** of a trailer. Left off, its brakes stay applied, and so do those of the trailers behind it; the driver is told when he pulls away.
  - **Transfer hoses** between a front tank and the implement behind the tractor, for seed, fertiliser or spray, and between a tank and the tool it carries. The pipe along the tractor shows as soon as the front tank and the rear implement are both attached, and each of them has its own hose to carry to its end of the pipe. With a hose left off at either end, nothing comes from the other tank: the implement works from its own tank where it has one, else it does not start and the driver reads `Connect the transfer hose first.` at its start key, at the key of the machine that carries it, at the one-key sequence that starts the hitch, as he lowers it and as he drives with it lowered or turned on; the sequence that stops and lifts it always answers. Two machines linked by several hoses, as a sprayer and its front tank, need all of them. A boom that starts as it comes down starts by itself once the hose is on. The pipe goes with the first of the two to be detached, and the hose of the other one comes back on its implement. Where a slurry tanker and the filling arm on the front of its tractor draw the hoses between them, you carry the slurry hose from its strap on the tank to the end of the arm, behind the cab, and connect the hydraulic hoses of the arm together there: without the first nothing comes in through the arm, without the others it neither moves nor folds.
- **Hoses one by one**: with `Hoses One by One` on, each hydraulic hose, each transfer hose, each air line and each cable has its own pictogram and is taken alone, one in the hand at a time; each free socket of the tractor that fits it shows its pictogram and you choose the socket, which the savegame keeps. The hydraulics work once every hose is on a socket. When the tractor has fewer sockets than the implement has hoses, they work once its hoses fill them all: the hoses left over stay stowed without a pictogram, and the implement works whole as in the game; while another implement holds one of those sockets, they do not work. The air lines of a trailer follow the order of the real machine, the yellow line then the red one to connect, the red one then the yellow one to disconnect; in the other order the key answers `Connect the yellow line first.` or `Disconnect the red line first.`, and the trailer stays braked until both are connected. With the setting off, the hoses of one kind are taken and connected together in one handful, each on the socket the game gives it. A coupler of its own a machine draws, as the multi-coupler of a header, keeps its gesture in place: hold the key on it.
- **Parking brake and wheel chocks**: a trailer or a trailed implement has its own parking brake, set on the left side of its chassis or on the drawbar of a car trailer, and the chocks of its wheels, placed and removed together, each with its pictogram and its key to hold, the trailer standing still. Detached, orange is left to set and green is set; attached, orange is left to take off and green is off. A semi-mounted implement whose maker drew chocks has the chocks alone. Where the maker drew them, the crank turns and the chocks leave their holder; elsewhere two chocks appear at a wheel, and the pictogram alone shows the brake. A chock without a holder drawn on the implement is seen only while it is placed. An implement that stows its chocks as it folds has them off once folded, and a header hung on its harvester leaves both to the game.
  - **Detached with neither**, a trailer without air lines rolls away as soon as the slope beats its tyres, sooner on a road than in a field, and a message tells you as you detach it; an implement resting on its tools stays there. A trailer with air lines holds: its brakes apply by themselves.
  - **Pulling away** with the parking brake on, the trailer drags; with the chocks left, its wheels stay locked and slide. The driver reads `Release the parking brake of the trailer first.` or `Remove the wheel chocks of the trailer first.`
  - **What the game sets**: a new trailer, one brought back to the shop and one detached in a savegame from before have both set, an attached one has them off. Changing the setting brings every trailer back to this, both set on a detached one and off on an attached one. A worker, a Courseplay or AutoDrive driver and a machine that has driven by itself for five seconds take them off, and a trailer nobody detached by hand is left with both set.
- **Detaching**: disconnect everything first. Otherwise a message names what is still connected, and its pictograms blink for a few seconds.
- **What stays automatic**: a worker connects what is missing as he takes the machine, a Courseplay driver too and an AutoDrive one within half a second, and so does a machine that has driven by itself for five seconds; contract implements and those delivered attached stay as in the game; an implement attached in a savegame from before manual attaching has everything connected and its top link fitted, and so have the transfer hoses of a savegame from before they were connected by hand. Where the tractor draws no pipe between the front tank and the rear implement, there is no transfer hose to connect and the product comes as in the game; a transfer hose handed on by the implement ahead connects by itself. A hose the tractor has no socket for is not asked for and stays loose, as the air lines of a trailer behind a tractor without air brakes: that trailer brakes as in the game. A shaft or a hose that an implement hands on to the one behind it, as a combined plough does, follows the couplings of the implement ahead as in the game.
- **Settings**: `Attaching on Foot`, `Manual Connections`, `Hoses One by One` and `Parking Brake and Wheel Chocks`, shared by the game, are on by default. With `Manual Connections` off, everything is connected again at once; changing one of the first three puts the hoses players carry back on their implement. With `Parking Brake and Wheel Chocks` off, detached trailers hold and their chocks move by themselves, as in the game.
- The two lower links are hooked in one press, and an implement without its top link stays upright, on the ground or in the air if it was attached with the links raised; a machine that lifts by its own folding still lifts an implement it carries without its top link; the top link comes off as soon as the linkage is down, even on an implement its own folding still holds up; a hitch or an implement drawn without a top link has no such gesture, and a linkage whose top link the game hides at rest shows it once fitted. Two implements with a PTO shaft on the same PTO of a tractor: the second is refused by hand, and when the game attaches or detaches it, the shaft of the first may come off as in the game; its pictogram turns orange again and the key puts the shaft back. The hydraulic, electrical and air sounds are those of the game, and a machine that already has its own keeps it; a transfer hose plays the latch of the game; the PTO shaft and the top link play recordings of a ball lock and of a steel pin.
- A trailer without its air lines is braked at once. An implement that draws no hydraulic hose asks for none. With the hydraulics off, what you command is refused, but what the game moves by itself stays as in the game: an implement settling on the ground or coming back to its transport position when attaching and detaching, a pipe already out that follows a trailer; and a movement under way ends.

## Drivetrain and Parking Brake

Tractors and other field machines get the drivetrain controls their axles allow; cars and trucks are left as they are. Articulated machines drive all their wheels at all times: they have no drive mode and keep their differential locks. Every machine gets a parking brake.

- **Drive mode** (`Left Alt + 1`): `2WD` or `4WD`, and `4WD AUTO` on tractors from `1993`. On a tractor in 4WD, each axle takes the drive the weight and grip of its wheels allow, so a front axle lightened by a heavy pull no longer gets half of it. In AUTO, the front axle stays engaged up to `20 km/h`: it disengages above that speed and past `25°` of steering, a degree short of full lock on a tractor that steers less, and engages whenever you brake. Only the front axle lamp shows AUTO engaging and releasing. The front axle lamp stands left of the speed dial, the drive mode written beside it and the differential lock lamp next to them; a machine with a dashboard screen reads its wheel slip under them, in percent.
- **Differential lock** (`Left Alt + 2`): keeps the two wheels of an axle at close speeds, so that one of them no longer races far ahead of the other, as when ploughing with one wheel in the furrow, on a slope or on a slippery patch. It adds no grip of its own. On a machine with four tracks, it works between the left and right tracks of each axle. On tractors from `1993`, it engages the front axle with it and releases by itself above `20 km/h`, past `15°` of steering and when you brake; on older tractors and other machines, it releases by itself above `10 km/h`. Once released, engage it again by hand.
- **Drivetrain stress**: turning on a high-grip surface with the differential lock engaged, or with `4WD` chosen by hand, strains the drivetrain and wears the transmission. A warning tells you: release the lock or disengage the front axle before you turn. The front axle engaged by AUTO causes no stress.
- **Parking brake** (`Left Alt + 3`): a new machine is delivered with it applied.
  - Recent CVT and powershift machines, from `2010` on, apply it by themselves when you leave the machine at a standstill, when you stop the engine or after `45` seconds standing still, and release it as soon as you press the throttle. With the engine off, it cannot be released.
  - The others have a hand brake that you apply and release yourself. Leave the machine with the brake released and it may roll down the slope; with the engine off, a manual gearbox left in gear holds it. Drive against the brake and the brakes wear.
  - AI workers release it when they take the machine and apply it when they hand it back.
- **Trip meter** (`Left Alt + 4`): a short press switches the speedometer line between `ODO` and `TRIP`; hold it one second on `TRIP` to reset the trip meter. It is saved with the machine.
- **Fuel consumption**: under the speedometer, what the engine burns now, then its average per hour and per hectare worked since the last trip meter reset. Hectares count only while an implement works.

## Electrical System

Every machine has the battery, the alternator and the starter of its size and its age: an 80 hp tractor of 1985 carries 120 Ah and a 50 A alternator, a 300 hp tractor of 2018 carries 210 Ah and 220 A. There is nothing to set.

- **A healthy machine that works looks after itself.** A start is given back to the battery in four to five minutes of running. Up to 80 % the battery takes whatever the alternator can spare; the last fifth comes back slowly, over about five hours.
- **Lights left on with the engine stopped** flatten the battery in three to six hours of game time, sooner on a machine loaded with work lamps. Beacons and turn signals draw on it too, halogen ones far more than LEDs.
- **The cold keeps part of the charge out of reach.** A battery needs about 12 % to start at `10 C`, 25 % at `0 C`, 40 % at `-10 C` and more than half at `-18 C`. The charge comes back as the weather warms.
- **The starter no longer rolls dice.** The same situation always takes the same time. It turns slower, with a lower sound, when the voltage drops: cold, a battery running empty or aged, corroded wiring. A cold engine drags it too, its oil thick: on a full battery it turns about `250 rpm` on a mild engine and `150 rpm` at `-19 C`. A diesel needs about `100 rpm` to fire; slower, the starter turns without the engine catching. Insisting drains the battery; when it can no longer turn the engine, the starter only clicks and each start attempt says **Battery too weak**; a machine without a controller built before 1990 also switches its ignition on and lights its battery lamp red when it has one.
- **One press starts every engine.** The starter turns on its own until the engine catches or you press again; an engine colder than `-10 C` or a fault that makes starting hard keeps it turning longer. If the engine has not caught, press again: the cranking already done counts. A press while the starter turns stops it and switches the ignition off. A dead starter only clicks: the start fails as soon as it should turn. With the game's automatic start, the game starts the engine for you; after a failed start, it waits for your press. With an ignition key plugged in, each turn of the key to start launches one start: after a failed start, a stall or an engine stopped with the key left on, turn it back to off before starting again.
- **A starter cranked too long overheats.** It heats as it turns, faster in the cold, and cools at rest. On a mild day, `30 s` of cranking from cold bring it to the most its winding takes, and `2 min` of rest cool it down again (`10 s` and `40 s` for a car). Past that, its wear doubles every `10 C`: an overheated starter fails sooner, weaker at each stage until it no longer turns. Cranking again before it has cooled heats it further. After `20 s` of cranking from cold on a mild day (`7 s` for a car), sooner in the cold or when cranked again before it has cooled, a message at the centre tells you to stop and let it cool, as long as it turns.
- **Each kind of machine has its starter.** On a hard start a car, a tractor up to 150 hp, a larger tractor and a heavy machine such as a truck or a harvester each crank with their own starter, slower as the battery and the cold slow it. Once the engine catches, the machine starts on its own engine sound.
- **A failed alternator** leaves the machine running on its battery: two to three hours at night with every light on, four and a half to six and a half by day, while the voltmeter reads the battery instead of `14 V`.
- **The charge lamp lights red, with its alarm, when the alternator gives nothing or has lost half its output**: a broken belt, a dead alternator. A sulfated battery, a bad contact or more draw than the alternator gives light no lamp: the battery quietly empties. On an electric machine the lamp watches the converter that charges the auxiliary battery.
- **Machines with a controller warn of a low voltage.** When the voltage stays under `12.5 V` for `5 s` above `1500 rpm`, or under `11.2 V` between `512` and `1500 rpm`, the warning lamp lights orange with its beep and the diagnostic tool stores the code; on a 24 V machine, under `24 V`.
- **The battery ages with the calendar.** It lasts five and a half years of the game calendar on average, counted in the months of the machine's age, whether it works or stands; engine hours do not wear it. It holds less as it ages and fails at the end of its life. A used machine comes with a battery that has aged since the seller last replaced it.
- **A battery left flat sulfates.** Emptied and left uncharged, it keeps for three days of the game calendar; then sulfation sets in and worsens one stage each week, and after 24 days the battery is lost. Recharging it stops the count; once begun, sulfation still worsens as the machine works. The charge the cold keeps out of reach does not count as flat.
- **A dead battery stops the engine**, lights out. A machine without a controller built before 1990 stops its mechanical injection pump with a cable: it keeps running on a dead battery, lights out, and no longer restarts once stopped. The trolley's charger, connected in charge mode or in start mode with the engine stopped, feeds the circuit: the lamps and the controllers come back while it does.
- **Workers switch their lights off** when they stop their engine to wait, and light them again as they leave. Your own lights stay as you set them.
- **Wheel loaders above 110 hp, forestry machines, trucks, self-propelled beet and potato harvesters and beet loaders run 24 V**, on two 12 V batteries of 180 Ah in series. The voltmeter reads `28 V` running and `25.2 V` at rest, the report shows a **24 V Battery**, and with their larger batteries they hold longer: a 250 hp loader keeps its lights on for eight hours with the engine stopped. Jumper cables never link a 12 V machine to a 24 V one.

### Battery disconnect switch

Every machine carries a battery disconnect switch: stand on foot facing the machine and press `Left Alt + 5`. With the battery disconnected the machine has neither starter nor lights, and its battery only loses its own self-discharge: about 2 % a month at `20 C`, half as much every `10 C` colder, twice as much every `10 C` warmer. The info box says **Battery disconnected**, and a start attempt tells you to reconnect it. The engine must be stopped to operate the switch. A worker reconnects the battery of the machine it takes.

Left connected, what a parked machine loses depends on its electrics. The durations below start from a full charge and run on the game calendar, at `10 C`: a game month counts as a real month, whatever the number of days per month.

- **Sound electrics without electronics**, on machines without a controller, draw nothing: the battery only loses its own self-discharge, as if disconnected.
- **Electronics**, on machines with controllers, keep drawing a little current: a 120 hp tractor of 2005 no longer starts after three months, a 300 hp tractor of 2018 after almost five.
- **Failing alternator diodes or corroded wiring leak more at each stage**: four to seven weeks at the first stage, five to nine days at the last.
- **On an electric machine, worn wiring leaks too**, a little more as it wears, up to the leak of a first stage.
- **A worn or sulfated battery empties faster on its own**, even disconnected: in six months a sound battery loses about 6 % of its charge, one with half its capacity left about 12 %, one with a quarter 25 %.

### Tow bar

The **tow bar** costs **138 €** in **Objects > Maintenance**. It weighs 18 kg: carry it by hand to where you need it, or strap it onto a trailer. Once a machine holds one of its eyes, it no longer comes off by hand. It gets dirty and wears like any machine, its eyes first.

Hitch the ends in either order: one to the tractor that pulls, the other to the trailer hitch of the broken-down tractor or of its front weight. Each tractor hitches its own end: bring the free eye in front of its hitch and press its attach key.

With both eyes held, the tractor you drive with its engine running tows the other one: it rolls freely whatever its parking brake, its parking brake light off, steers into your tracks and does not brake: your tractor stops both, and its weight counts in what your tractor tows. A player sitting in the towed tractor cannot steer it with the engine off, the bar steers it; it brakes only when that player brakes. When both tractors are driven with their engines running, or none is, neither is towed and each keeps its own brakes. When the towing stops, its parking brake holds again. Each tractor unhitches its own end with its attach key, and can hitch it again at once. A weight holding the bar cannot be detached.

### Jumper cables and charger

If a battery is too weak to start, jumper cables link both batteries into one circuit: the donor supports the starter and refills the weak battery while they stay connected. The weak battery stays in the circuit and shares the starter with the donor, giving even the charge the cold kept out of reach: a large tractor can start from a smaller machine. With the cables in hand, stand on the battery's side of a machine, within `3 m` of it, and aim anywhere at it: **Connect jumper cables** takes the cable in under the machine by its battery, its clamps inside with the posts and out of sight, and **Disconnect jumper cables** takes them off a machine already connected; driving either machine off disconnects them, and so does a machine that creeps past their end. Anywhere else around the machine, a message tells on which side its battery is: on the right by the steps on most tractors, on the left by the ladder on the large ones, on the left between the wheels on combines. The place depends on the type of machine alone, the same for every machine of a type, mods included: the makers' own on tractors, combines and forage harvesters, that of the nearest of them on the other farm machines, and that seen on the game's machines for trucks, cars, loaders and forestry machines. The cables are `6.1 m` long, counted from one battery to the other, under the two machines and around whatever else stands in between: a third machine, a wall, a tree or a pallet. With one machine clamped, a message counts down the metres left as you walk away, over the last two; past the end of the cables, the clamps come off. Put away with one machine clamped, the cables leave their other end on the ground by its battery while you fetch the second machine: take them back in hand to go on. Driving the clamped machine away takes them off.

The **Diagnostic Trolley**, a Telwin trolley carrying the **Doctor Charge 155 Connect** charger, costs **1,100 €** in the shop's `Maintenance` category, where it waits once bought, or in **Construction > Buildings > Tools**, where you place it yourself and the game adds its placement cost. Push it by the battery of a stationary RMS vehicle belonging to your farm, its leads being **3 m** long, stop its engine, and use **Connect charger** on foot, within **2 m** of the trolley and turned towards it. Choose **Charge the battery** or **Starting aid**, then select the vehicle if several are in reach. Too far from the battery, counted around what stands in between, a message names the machine and tells on which side its battery is. Left alone, the trolley stands on its brakes: walking or running into it barely moves it and does not tip it over, and it rolls again as soon as you push it. A machine can knock it over, like any light equipment: use **Reset** on the in-game map to bring it back.

- **Charge the battery** gives the charger's full 150 A, within what the battery takes: an empty battery is back to 80 % in 40 minutes to a little over an hour of game time depending on its size. A 24 V machine takes the 80 A the charger gives at 24 V: 80 % in 1 h 48.
- The charge then finishes slowly: the last fifth takes about five hours. A healthy battery takes this current without harm; the charger lowers it on its own as the battery fills.

Charging continues while you work elsewhere and during workshop work, follows the game's time speed and resumes after loading the save; no charging takes place while the game is closed. Disconnect before starting, or reconnect for **Starting aid**. Like the real charger, START works on 12 V machines only. In START, the charger holds the machine's circuit at its own voltage from the moment it is connected: the voltmeter reads 14 V and the battery takes up to 150 A. While the starter turns, the charger gives its 200 A and the battery, left in the circuit, gives the rest, down to the charge the cold kept out of reach. Once the engine runs, the charger supplies no current and prompts you to disconnect. A battery with nothing left at all needs a moment on the clamps first: about a quarter of a minute for a large tractor, longer for an engine that is hard to start. If the battery runs out under the starter, the start stops: wait the 30 real seconds between attempts, during which the charger keeps filling the battery, and try again. Starting aid does not repair battery faults or wear: a badly sulfated battery still does not start on it.

The HUD and charger display use the same circuit voltage as the vehicle HUD, together with battery level and actual delivered current. Its display shows the nominal 12 or 24 V of the machine and the process: the starting aid alone, or the Pulse-Tronic charge with its phase, 4 up to 80 %, 5 up to 100 %, 7 holding the charge. A notification tells you when the battery is full, when the charge stops without you, and when the lights and accessories draw more than the charger gives. Use **Disconnect charger** at any time, including after a full charge. Its two leads leave the trolley for the battery, go in under the machine by it, their clamps inside with the posts and out of sight, and follow the trolley when you push it. Moving the trolley or the connected vehicle does not interrupt the connection as long as the leads reach the battery. Past their 3 m, or on an invalid connection, the charger disconnects and clears the old readings. A charger and jumper cables cannot be connected together.

The intermediate shelf has separate spaces for a grease gun and an air blower bought by your farm, and the bottom shelf takes the jumper cables, coiled flat. Within about a metre of the trolley, on any side, the green outline of each empty space shows where its tool goes: with the tool in hand, the activate key puts it down. Jumper cables put away come off the machines they were clamped on. With empty hands, look at a stored tool and the same key takes it back. The tools stay on the trolley when you move it.

### Diagnostic tool

The trolley takes a **Jaltest AGV diagnostic tool** as an option: a rugged laptop open on its top shelf, with the multibrand agricultural software. Choose **Yes** for the diagnostic tool when you buy the trolley, on the purchase screen of the shop or, in **Construction > Buildings > Tools**, with the key that shows the configurations, for **4 880 €** in all, plus the placement cost in Construction, or add the tool to a trolley you own with **Configure** at the workshop for **4 080 €**. The first year of the software licence comes with the kit, and the bottom bar of the software gives the days of licence left, in days of the game: the licence runs twelve months of the game to the day, whatever the days per month. Expired, the software still reads the fault codes but no longer gives their technical information (part at fault, repair time, where to repair it, troubleshooting) nor the maintenance data, as a multibrand Jaltest does; **Renew license** in that bar buys a new year, **595 €** scaled to the Economic Difficulty.

On foot near a trolley carrying the tool, look at the laptop: the action becomes **Use diagnostic tool** and opens the software full screen, at the mouse or the controller. Around the trolley, the key opens the laptop you look at, puts away the tool in your hand, takes the stored tool you look at with empty hands, and otherwise works the charger. The tool needs no charger. The software is laid out as the real Jaltest AGV: a tool bar, a navigation bar with the path of the machine and controller, the diagnostics menu on the left, an action bar on the right and a status bar with the licence and the time. Entries and icons RMS has nothing behind are greyed out, as the real software greys what is not bought or not available: the wiring diagrams, GRP, VIN INFO, OEM RP1210, the printer, the screenshot, the modules other than AGV. Each list has its search field: type a word and the list keeps the lines that contain it, capitals and accents aside; the field empties when you change page, and the keyboard icon puts the typing into it. The report icon, at the top and at the bottom of the action bar, opens the report preview of the plugged machine: every scan and clearing of the tool on it, the newest first, with their date, hour meter and codes, as its maintenance log keeps them. The software opens on its home page, the cable plugged or not, and scans nothing until you choose AUTO or All Systems Scan. Escape, or the back button of the controller, and the minimize icon close the screen: opened again from the same trolley on the same machine, the software comes back on the page you left. The cross closes the software: it opens again on the home page, or on the scan if you closed it while the scan ran, which carries on in the trolley.

- **The home page** shows the agricultural module with its families of machines: **Tractor**, **Harvest equipment**, **Self-propelled and trailing implements**, and ISOBUS; a family lights when the **2.5 m** cable of the tool reaches the cab of one of your machines. The cable of the tool is plugged at one moment only, when you choose the machine: the software asks **Plug the tool's cable into:** the machine, **ACCEPT** plugs it and **CANCEL** leaves it unplugged. Plugged, the screen of the laptop on the trolley lights and the cable icon of the navigation bar turns green; the icon only shows it. **AUTO** opens the scan of the machine already plugged, starting it if it has not run yet; with no cable plugged, it offers to plug the nearest machine ready and then opens its scan, or tells why the nearest machine cannot be plugged. A family lists its brands and models in reach, each with why the tool can or cannot be plugged into it: the machine stands still, and it carries a controller (a combustion machine that uses AdBlue or was built from 2000, a tractor built from 1996 with a variable gearbox, or an electric). A model offers to plug the cable into it, or to move it there from the machine it is in, then opens its **System selection**, the list of its controllers. Select a controller and click **Connect** to open its tiles, without scanning the others; **All Systems Scan** starts the scan if the machine holds current; neither plugs anything. In a controller, **Disconnect** ends the dialogue with it, as on the real software, and goes back to the scan or the system selection it was chosen on: the tool stays plugged and the scan is kept. The cable runs from the box beside the laptop in under the cab, on the side the trolley stands, and hangs from the box under the side tray once unplugged, strapped in loops, its green round plug at the end. It comes out when you plug it into another machine, or when it no longer reaches the cab. One tool per machine; the charger of the same trolley can be connected at the same time. In multiplayer, a cable another player has just moved stays where it is: the software says so.
- **All Systems Scan** reads the controllers of the machine one after the other, in about two minutes, a window showing its progress; the arrow of the action bar runs it again. The list shows the codes as the scan read them: a code stored after it waits for the next scan, and a fault gone since stays as the scan read it. The fault code reading of a controller asks it, when opened, what it reads now, even with the engine stopped: it can differ from the scan, as on the real software. The technician switches the ignition on: the engine may stay stopped, only the battery of the machine must be connected at its switch and hold current; disconnected, the top of the page reads `0 V`, as the voltmeter. A battery too weak to crank, which leaves every lamp dark, or power cables cut at their last two stages leave every controller silent: the page says that no controller answers, until the battery is recharged or replaced, jumper cables are linked or the trolley's charger feeds the circuit, in charge or start mode; cut cables answer only once repaired. Each controller lists the fault codes it stores, as the real standard writes them (SPN and FMI, with their wording): engine, transmission (powershift, semi-powershift or variable gearbox), central computer (hydraulics, power take-off, brakes), hitch control, remote valves, dashboard, and on an electric its inverter, traction battery, converter and charger. A fault stores its code once it lights its warning light; the failure mode follows the colour of the light. The engine controller also stores what it measures: the coolant temperature from `99 °C`, `110 °C` and `115 °C`, a low coolant level, a clogged air filter, and the oil pressure under its lamp threshold, or under `100 kPa`. The transmission controller stores its oil above `105 °C`, the central computer a hot separate hydraulic oil and a low hydraulic oil level. The dashboard controller stores a charging output halved or lost and a low voltage, above or below `1500 rpm`; on an electric, the converter stores its own output. On an electric, the inverter stores the drive overheating above `75 °C`, and the traction battery its temperature above `45 °C` and `50 °C`, and its cut. A lamp no controller lights, such as that of a clogged gearbox filter, shows as a light without a code.
- **The controllers keep their codes in memory**: each code is active while its controller detects the fault and previously active once it no longer does, with how many times it appeared and its freeze frame data, taken each time it appears (game date and time, hour meter, engine speed and load, coolant temperature, speed, and the oil pressure or the traction battery temperature). The memory follows the machine with the ignition on, stays with the savegame and reaches every player. The bin beside a controller, in the action bar or the **Fault code clearance** tile clears the previously active codes after a warning; active codes stay until their fault is gone. A workshop repair that reads the controllers clears the previously active codes too.
- **Connect** on a controller opens its tiles, only those it has: **Fault code reading**, **Fault code clearance**, **Measurements**, **Actuate components** and, for an engine with a particulate filter, **Maintenance**. A code, clicked in the scan or in the fault code reading, opens under three tabs: freeze frame data, help and components of the fault code, troubleshooting. The help tab explains it. For a fault only the tool locates, electronic or high voltage, it names the part, its repair time and where it can be repaired; with the licence running, the scan or the fault code reading that reads its code finds it as an inspection would, and the workshop repairs it without one. The worn bearings of an electric motor give no code before their last stage, where the breakdown shows itself: until then, an inspection finds them. For any other, it names the system: the code says what the machine measures, an inspection at the workshop finds the part. A note at the bottom of the tab tells the two cases apart, part identified or part not identified; the second goes once the part is found.
- **Fault Code Troubleshooting**, the third tab of such a code, says where to look. Its numbered steps take one part or reading each: first what you check yourself, such as a fluid level, the radiator or the lights, with what the tool reads live or froze with the code; then the components you test yourself with Actuate components; then the other parts that can give this code on this machine, in the order to inspect them, each with the first inspection that finds it, Visual or Standard; one already found shows in red. The tab never tells which of the parts has failed. A clogged air filter or a hot traction battery has no part to inspect.
- **Measurements** shows what a controller reads live, four times a second: tick the readings to display, the groups ticked on the left choosing which ones the list shows, then the gauge of the action bar shows them one per line, as the real software lists them. The engine gives its speed and load, the coolant temperature, the oil pressure, the fuel supply pressure (`80 kPa` with the engine running, `150 kPa` while its pump primes, lower on a worn pump) and its hours, the speed of a fan it drives (the engine speed, less the slip of a faulty clutch), the coolant level (`OK` or `Low`, from 1981), and on machines that have them the AdBlue pressure (`900 kPa` while its pump runs), the AdBlue level and the soot load of the particulate filter, which calls a regeneration at `100 %`. The transmission gives its oil temperature, the central computer the temperature of a hydraulic oil apart from the gearbox's and the hydraulic oil level, the dashboard the battery voltage and the speed; on an electric, the inverter gives the motor temperature, the traction battery its temperature and state of charge. Only what RMS simulates is shown, so a controller that measures nothing of it is left out. With the engine stopped, its speed, load and oil pressure read zero; while the starter turns, the engine speed is the one the starter gives. A disconnected or flat battery stops the reading, as for the scan; an expired licence does not.
- **Maintenance data**, in the diagnostics menu, gives the maintenance plan RMS applies to the machine, as the real software gives its maker's sheets. On the left, each maintenance level with the hours and the months run by the oils it is the first to change, out of their interval, in red once late; the level recommended for the machine is marked, and the next service is written under the sheet with the time left to it. On the right, what the selected level does: its interval, each oil and the coolant drained, with the capacity of the circuit, or topped up, the air filter blown or new, the filters changed and the checks of the major service. The engine oil comes with the grade to buy: `10W-40` on a machine with AdBlue or a particulate filter, as a note under the list says, `10W-40` or `15W-40` on any other, the note then asking for `10W-40` below `-10 °C`. With the battery disconnected, the plan stays readable without what was run of it; with an expired licence, the page is no longer available.
- **Vehicle technical data** and **Repair times**, in the diagnostics menu, open the same page on its two tabs, as the real software does. **Technical data** lists under **Types** each fluid of the machine (engine oil, coolant, transmission oil or the common transmission and hydraulic oil, hydraulic oil, AdBlue) with the capacity of its circuit, the engine oil grades (`10W-40`, low ash, on a machine with AdBlue or a particulate filter, `10W-40` or `15W-40` on any other) and the products of the shop that suit it. **Repair times** lists under **Types** each system of the machine with the time of a standard repair of each of its parts, the time the workshop counts, longer on a more powerful machine. Without current the page stays readable; with an expired licence it is no longer available.
- **Special functions (shortcuts)**, beside the System selection, lists every component test and the particulate filter regeneration of the machine, controller by controller: select one and click **Connect** to go straight to it.
- **Troubleshooting by symptoms** starts from what you see or hear on the machine, as the real software does: hard starting, irregular running or stalling, a lack of power, white or black smoke, a high oil or fuel consumption, a knocking engine, overheating and a low oil pressure under the engine controller; a starter that will not crank and a battery that will not charge under the dashboard; a slipping transmission and an overheating transmission oil under the transmission; slow hydraulics, an overheating hydraulic oil and a hitch that will not lift under the central computer, or the hitch control on a machine that has one. A controller lists only the symptoms the machine can show, and only the controllers the machine carries: no engine symptom without an engine controller, none on an electric. Select one: its guide takes the numbered steps of the fault code troubleshooting, with what the tool reads live instead of frozen: what you check yourself, the components you test with Actuate components, then the parts that give this symptom in RMS on this machine, the quickest to repair first. A part already found shows in red while its fault acts and gives this symptom; a quick-fixed fault does not. The guide never tells which part has failed. Without current it stays readable without its live values; with an expired licence the page is no longer available.
- **Actuate components** lists the components a controller switches on and off, as the real software does: the preheat relay and the fuel supply pump with the engine stopped, the AdBlue pump, the piloted fan with the engine running, the 4WD engagement, all with the machine standing still. Select one, then **Activate** and **Deactivate**, which switches the component off and ends its test: the page shows the component and the test as activated or deactivated, never whether the part works; you check it on the machine, as a technician does. A healthy preheat relay clicks, heard around the machine, and the glow plugs drop the voltage at the top of the page, for 15 seconds at most; the fuel pump primes for 40 seconds and the AdBlue pump builds its pressure, read on the Measurements page; the fan runs at the engine speed there; the 4WD engages and disengages, its solenoid clicking, and the 4WD symbol on the dashboard follows the axle. A component that does not answer has failed: no click, no voltage drop, a pressure too low or none, a fan behind the engine speed, a 4WD that will not engage or will not let go. That fault is then found, and the workshop repairs it without an inspection. The test lasts until you deactivate it, disconnect from the controller or connect to another, open another special function, unplug the tool, the machine moves, the battery loses its current or you test another component; the 4WD then goes back to the driver.
- **Maintenance**, a tile of the engine controller on a machine with a particulate filter, lists its actions, as the real software does: **Particulate filter regeneration**. It gives the initial conditions first, then the regeneration progress, the soot load, the ash content, the engine speed, the coolant temperature, the gearbox position and the speed, a bell or a triangle beside each value that keeps the regeneration from starting. The conditions: machine stopped, gearbox in neutral on a gearbox with gears, engine running, coolant above `60 °C`, as a real Fendt 900 Vario asks. Under `100 %` of soot no regeneration is needed; from `100 %` the engine runs it by itself; once the filter is saturated (`144 %`, engine limited to `1500 rpm`), only the check mark of the action bar runs it: with the PTO off, the engine runs itself up to `71 %` of its rated speed (`1500 rpm` for `2100 rpm` rated), the filter's limit lifted, for about 25 minutes on the hour meter, then back to idle; the soot burns down to the ash level, the engine light goes once it is under `114 %`, the filter light at the end. Stopping the engine ends any regeneration, as does a coolant under `70 °C` for the engine's own and at or under `60 °C` for the tool's, the soot burnt staying burnt. The cross of the action bar, driving off or unplugging ends the tool's regeneration only: the engine drops back to idle, limited to `1500 rpm` again while the soot is above `114 %`, and the filter is no longer saturated, so the engine carries on with its own while it runs. A filter full of ash or failed cannot be regenerated: it must be cleaned or replaced. With the game's automatic engine start, a saturated machine with the tool plugged in keeps its engine running when you get out, as the regeneration needs; a stopped engine is not started for it, and after the cross or unplugging this option switches the engine of an empty machine off as usual. A disconnected battery stops the page; an expired licence does not.

The reading is free and goes to the maintenance log of the machine. The mobile and personal workshops need no cable: with a Diagnostic Trolley carrying the tool in the workshop area, as for the oil cans, they run Standard and Complete inspections on machines with a controller, read the fault codes during a maintenance and repair the electronics; without one, or with its tool plugged into another machine, they refuse that work and say so, unless `Equipment Limits Workshops` is off in the settings. A mobile workshop without an area of its own takes a trolley within **4 m** of the machine. The workshop keeps the trolley it started with until the work is done, and its repair clears the codes even with the battery disconnected or flat, storing no new one. A machine without a controller has nothing for the tool to read: both workshops run every inspection on it and repair its wiring without the tool, and their inspection table says the wiring is checked with a multimeter. With this setting on, a mobile workshop still refuses heavy dismantling, high voltage and overhauls.

Diesel preheating starts automatically below `25 C`. It remains short in mild weather and lengthens progressively as the engine gets colder. At `5 C` and above, failing glow plugs do not affect the start; below that, they lengthen it, and once they have failed completely the engine no longer starts. They light no lamp: a slow cold start, white smoke and an uneven cold idle give them away. A failed preheat relay flashes the preheat lamp for a minute after the ignition is switched on.

## Electric Vehicles

An electric machine is tracked like any other, with the parts it really has: an electric motor in place of the engine, a traction battery in place of the fuel system, and power electronics in the electrical system. It keeps its auxiliary battery, in 12 or 24 V like the machines of its family, its cooling circuit, its reduction gear or gearbox, its hydraulics and its chassis.

- **The traction battery ages.** It holds less energy as it wears, down to four fifths of its capacity at the end of its life. Deep discharges, a heavy sustained draw and heat age it faster. The gauge, the charging station and the report all read the capacity it has left, in kWh, and the workshop restores it.
- **Cold costs range, power and charging speed.** Below `10 °C` the pack gives less: a fifth of the range is gone below freezing and half below `-20 °C`, with less power to match. A cold pack also charges slower, at half the station's power at `0 °C` and a fifth at `-10 °C`, and you only pay for the energy received.
- **Heat follows work and charging.** The drive cooling circuit and traction pack keep separate temperatures. Work warms both; charging heat follows the energy the pack actually receives. Hot operation raises wear and lights the warnings.
- **Heat costs power, then stops the machine.** The motor loses power from `80 °C`, half of it at `90 °C`, and stops driving at `100 °C`. The traction battery loses power from `50 °C`, half of it at `52.5 °C`, and stops the machine at `55 °C` until it is back at `50 °C`. With both hot, the one that leaves the least power counts. To drive off again, let it cool, release the accelerator and press it again; the brake always works, and the cruise control switches off when the machine stops. A hot battery also charges slower, and charging stops at `55 °C`: start it again once the battery is back at `50 °C`. A hot motor does not slow charging.
- **The auxiliary battery still matters.** A converter charges it while the machine is on or plugged in. Flat, the machine will not wake up even with a full traction battery, and each start attempt says **Auxiliary battery too weak**. Jumper cables and the charger both work; an electric can receive a jump start but never gives one.
- **Only the fluids it carries.** An electric has no engine-oil service. Its gearbox, hydraulic oil and coolant keep their own deadlines; no visit is added for an absent circuit. Late service wears only the systems supplied by the overdue fluid.
- **Its own wear and failures.** The motor, traction battery and reducer respond to their own operating limits. Low RPM does not add lugging wear to an electric reducer.
- **High voltage at the dealer.** Its motor, traction battery, power electronics and high-voltage wiring are repaired, and their systems overhauled, by the dealer only; the farm and mobile workshops refuse that work, unless `Equipment Limits Workshops` is off in the settings, and still service the rest of the machine.
- **Its own dashboard lamps.** The engine lamp turns amber on a drive fault, with the alarm once it is severe. A turtle lights when a cold pack or the heat limits the machine's power. A battery lamp beside the warning triangle watches the traction battery, blue when the pack is cold and orange above `45 °C`, and the auxiliary battery keeps its own lamp. The coolant lamp watches the drive: lit above `75 °C`, it sounds its alarm from `80 °C`. The warning triangle turns red when the heat cuts the traction. There is no oil lamp and no glow lamp.

## Compatibility with Other Mods

AutoDrive, Courseplay, CVT Addon, Extended Leasing, Mobile Workshop, Realistic Harvesting and Variable Tire Pressure.

## Installation

1. Place the mod ZIP file into your FS25 `mods/` directory (do not extract).
2. Activate the mod in mod selection.
3. Access RMS from the fleet menu (`P` key), the in-game settings, and workshop interactions.

## Usage

### Running a service

1. Take the vehicle to a workshop. Available services depend on the workshop type.
2. To repair a fault the dashboard or the pre-use check shows, have it identified first by an `Inspection`; a `Maintenance` due also identifies a symptom the pre-use check shows and, where the workshop reads the fault codes, an electronic fault. Then choose the needed service, including `Top up` or `Repainting`.
3. Review the available options, price and duration before starting.
4. Read the report afterwards when the procedure provides one. The maintenance log keeps every past procedure.

### Reading the warning signs

1. Watch the dashboard indicators. A lamp lights for what the machine measures or its controllers detect, never for wear alone.
2. Listen for knocking, whistling, and grinding, and read the exhaust: black means the engine is choking on fuel it cannot burn, blue means it is burning oil, white means fuel is leaving the engine unburnt. A worn part shows itself this way, not on the dashboard.
3. Run a pre-use check when something feels off, then an inspection to identify the fault.
4. Repair early. Left to grow, a fault damages other parts and the bill grows with them, while its symptoms get worse.

### Leaving a machine out of RMS

1. Open the fleet menu (`P` key) and select `Mechanical Dashboard`.
2. In `Equipment fleet`, open a category or `All equipment`, highlight the machine, or an implement with grease points or tyres RMS follows, and press `X` (`Exclude from RMS`): RMS stops tracking the wear of the machine, and the implement no longer needs greasing and has its tyres left out of the wear of RMS. Either one then works with the power set by the game or by its mod.
3. Go back to `Equipment fleet` with the button under the list, open `Untracked equipment` in its place and pick a category: each machine states why it is left out, and `X` (`Include in RMS`) brings a supported machine back in. A machine that was never tracked starts from its resale value, like a used one. An implement takes its greasing back where it stood.
4. On a server, only an admin can make this choice, and a machine under a workshop procedure cannot be excluded until it is done.

Implements with grease points are listed in `Equipment fleet`, in their category beside the machines. Their row and file show the grease points due and how often they come back. The Wear card shows the implement's condition and the price of a workshop repair, which greases it too. A cutaway pin shows why it wears: green grease along the pin while greasing is up to date, bare ends in red with rust dust once it is overdue, and a circle around the grease fitting while there is something to grease. The line below tells whether the implement wears normally or faster, and how many times faster from 1.5 times on. Greasing stops the extra wear but repairs nothing: the scratches and the play of the pin follow the implement's condition, and only a workshop repair removes them. Implements without grease points, and those you excluded, stay in `Untracked equipment`. Implements that require tractor power show it under their category, in both lists.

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

## Changelog

### v1.0.0.0-beta.6

#### New Features

- Added tyre and track wear on machines, trailers and implements
- Added visible cracks on old tyres
- Added tyre pressure for roads and fields
- Added a small monthly air loss to tyres
- Added tyre punctures
- Added new and used tyres to the workshop
- Added tyre repairs to the workshop
- Added new tracks to the workshop
- Added an info card for the wheel you look at on foot
- Added the pre-use check for trailers and implements
- Added tyres to the pre-use check
- Added more visible breakdowns to the pre-use check
- Added engine oil leaks from the oil pan gasket and the rear crankshaft seal
- Added visible hoses and cables to the drum pump, jumper cables, charger and diagnostic tool
- Added the missing launch years of ModHub, base game and DLC machines
- Added a setting for realistic implement effort
- Added a setting for tyre and track wear
- Added a setting for instant tyre and track changes
- Added a setting for instant fluid top-up
- Added grease points to implements that had none, such as bale forks and bale grabs
- Added the reversible fan option to older machines

#### New Shop Items

- Added a 200 l compressor
- Added a tyre inflation kit
- Added a tyre plug kit

#### Changes

- Improved the pre-use check screen
- Improved the wear display of implements in the fleet menu
- Improved the next service display, which is now the same on all screens
- Improved the service recommendation to avoid unnecessary coolant changes
- Improved the diagnostic tool, which now reopens on the last page used
- Improved fault code details, which now tell whether the faulty part is identified
- Updated the model of the battery charger on the diagnostic trolley
- Improved texts in all 27 languages
- Changed the overhaul, which now renews the selected systems or the whole machine
- Changed the prices of the mobile workshop, which now charges a call-out fee
- Changed the dashboard of cars and trucks to a simple dial
- Changed the air blower, which now needs air from a tractor or the compressor
- Changed jumper cables and charger, which now connect on the battery side of the machine
- Changed menu keys to match the base game
- Adjusted resale prices, new machines no longer lose most of their value in the first hours
- Adjusted the duration of inspections
- Adjusted the duration of overhauls
- Adjusted service intervals to the year of the machine
- Adjusted engine load to include the drag of tyres and gearbox
- Adjusted engine oil ageing, which now depends on the fuel burnt
- Adjusted brand reliability
- Reduced labour costs in your personal workshop
- Reduced the price of temporary repairs
- Reduced the time a temporary repair lasts
- Reduced cold engine wear with 10W-40 oil
- Worn PTO clutches now slip on machines built before 1990
- Faulty powershift transmissions can now refuse to shift
- Worn knives now slow down sugar cane harvesters
- Machines can no longer be sold during a workshop job
- Removed AdBlue from mod machines too old to have it
- Removed service and greasing from the info box on foot

#### Fixes

- Fixed forage wagons and square balers slowing tractors down too much in large swaths
- Fixed semi-mounted ploughs losing their working angle
- Fixed the pulling force of the TMC Cancela TFR 250
- Fixed the engine load of sugar cane harvesters
- Fixed derated machines not moving while the PTO is running
- Fixed worn starters not starting a warm engine
- Fixed the engine lamp turning off with a faulty ECU
- Fixed gearbox noises that could not be heard in the cab
- Fixed the workshop screen after clearing fault codes
- Fixed the workshop screen after closing the service book while scrolling
- Fixed used machines losing or mixing up their service book after reloading
- Fixed repairs greyed out without a reason in multiplayer
- Fixed workshop quotes not listing all fluids in multiplayer

#### Info

- RMS settings are reset to default with this version
- Existing breakdowns may advance by one stage when a savegame is loaded for the first time
- Load and save each savegame once with this version before installing the next one

### v1.0.0.0-beta.5

#### New Features

- Diagnostic tool: live readings, maintenance and vehicle data, repair times and a full report
- Diagnostic tool: troubleshooting by fault code or symptom, component tests, filter regeneration
- Diagnostic tool: ten more controllers and their faults, Jaltest screens, licence in game days
- Added dashboard lamps for gearbox, PTO, 4WD, diff lock, brake, air filter, fan and hydraulic faults
- Added a dashboard screen to 1996-1999 CVT tractors and a gearbox oil lamp to older powershifts
- Fleet page: implements with grease points can be excluded from RMS, no Enter button on implements

#### New Shop Items

- Added a tow bar, and the diagnostic trolley to the shop's Maintenance category

#### Changes

- Changed dashboard lamps to light only for detected faults and removed the overload lamp
- Harvesters: engine load and header slip clutch fixed, a dead metal detector stops forage harvesters
- Workshop: a maintenance finds only what it sees or checks, electronic faults read by the tool
- Adjusted resale values, used offers, workshop quotes, overhauls, used part and tool prices
- Used machines: fewer faults after neglect, resale judged on care, clearer condition words
- Wear: harvesting parts, clutches and impacts adjusted, kept on loading, true causes in reports
- Starting: a too weak battery refuses each try and says so, the dashboard still lights up
- Temperatures: coolant warm at idle, gearbox oil warmer at work, viscous fan 1992, electronic 2006
- Improved exhaust smoke: leaves the pipe at its size, bends with the wind, no ball or jitter
- Improved the diff lock and 4WD: wheels of an axle kept close, each axle driven by its grip

#### Fixes

- Fixed wrong fault codes, faults found too early, and a barely late service refusing the warranty
- Fixed a physical ignition key stopping a running engine or retrying the start endlessly
- Fixed derated engines revving past their cap and losing the brakes with an automatic gearbox
- Fixed cans and cartridges falling through heaps, the AdBlue drum whitening in snow, a shop error
- Fixed exhaust smoke of joined players ignoring roofs or staying sheltered outside
- Fixed texts cut or shrunk in their boxes in several languages

### v1.0.0.0-beta.4

#### New Features

- Added a hydraulic oil overheating warning to tractors with a separate hydraulic oil
- Added a warning when the starter has turned too long
- Added a warning when the PTO shaft of a towed implement bends too far
- Added implement condition and a wear chart showing the effect of greasing in the fleet
- Added a load limit to CVT tractors at full load
- Added a sound when fan reversal starts and stops
- Added a dust cloud from the hood of tractors when the fan reverses
- Added a low coolant level warning on the coolant lamp, in orange, on machines from 1981
- Added power loss and a traction cut to electric machines whose drive or traction battery overheats
- Added slower charging of a hot traction battery, stopping when it overheats
- Added the inverter overheating and traction battery temperature codes to the diagnostic tool
- Added a fault code memory to the diagnostic tool, with freeze frame data and clearing
- Added a low voltage warning and its codes to machines with a controller
- Added a console command to clog or clean the radiator and air filter

#### Changes

- Improved the engine load of the power gauge, cab screens and engine sound on every machine
- Improved the power implements take, by their width, speed and what they take in
- Improved the readability of the engine remapping chart
- Changed messages to show only what no lamp, sound or player action already tells
- Changed the fan reversal key to no longer restart a reversal already running
- Changed the Exhaust Smoke setting so each player sets it for their own game
- Changed water pump failures: a worn bearing rumbles then seizes, a leaking seal only loses coolant
- Changed the diagnostic tool to read coolant, oil pressure and charging codes from measurements
- Changed the coolant lamp of electric machines to sound its alarm as power loss starts
- Changed the oil lamp to follow the oil pressure, which drops at a hot idle and as bearings wear
- Changed the charge lamp to light only when the alternator stops or loses half its output
- Changed batteries to age with the calendar instead of engine hours and to sulfate when left flat
- Changed self-propelled beet and potato harvesters and beet loaders to a 24 V electrical system
- Changed machines without a controller built before 1990 to keep running on a dead battery
- Reduced the self-discharge of batteries
- Debug window: added the oil pressure, the charging and the battery health and age
- Removed the Warning Messages setting
- Removed the voltage sag breakdown

#### Fixes

- Fixed oil overheating breaking the gearbox or hydraulic pump before the oil lamp lit
- Fixed machines parked in some farm buildings aging as if they were outdoors
- Fixed incomplete greasing schedules and incorrect next greasing dates
- Fixed the power of a remap or a return to stock only applying after reloading the savegame
- Fixed AdBlue and full particulate filter derating not always reducing the engine's power
- Fixed derated engines heating, burning fuel, smoking and wearing as if at full power
- Fixed the coolant lamp lighting on a cold engine with a full coolant tank
- Fixed a coolant leak reducing the engine cooling before the expansion tank was empty
- Fixed a battery replaced at the workshop keeping the charge of the old one
- Fixed misfires weakening brakes, and worn brakes or gearbox limp mode mishandling throttle on slopes

### v1.0.0.0-beta.3

#### New Features

- Added heat shimmer above the exhaust pipe of hot engines
- Added the AdBlue gauge and warning lamp to the HUD
- Added warning messages when AdBlue runs low or empty
- Added power loss on Stage IV and V engines when AdBlue runs low
- Added AdBlue drums and tanks to the drum pump
- Added the AdBlue tank level and preheat relay fault codes to the diagnostic tool
- Added wear and breakdowns to the header drive of combines and forage harvesters
- Added warranty refusal for header drive faults after late greasing or a seized slip clutch
- Added the sounds of the header belt squealing, slip clutch slipping and driveline breaking
- Added wear and greasing to the driveshafts of self-propelled mowers
- Added the average fuel consumption per hour and per hectare to the HUD
- Added the hours since the last service, gearbox oil temperature and rated PTO speed to the dashboard

#### New Shop Items

- Added TotalEnergies AdBlue 10 L can, 208 L drum, alone or two to a pallet, and 1,000 L tank

#### Changes

- Changed AdBlue consumption to follow the diesel burnt, by brand
- Changed AdBlue so that filling up with diesel no longer fills it
- Changed the AUTO drive mode to tractors from 1993 only
- Changed the front axle in AUTO to follow speed, steering and braking
- Changed the differential lock of tractors from 1993 to release with speed, steering and braking
- Changed the differential lock of tractors from 1993 to engage the front axle with it
- Changed articulated machines to drive all their wheels at all times
- Removed the Allow AUTO Drive Mode setting
- Removed the tutorial tips, their settings and their close key
- Changed the welcome window to the three rules for playing without constant breakdowns
- Improved the power gauge, dashboard driveline display, fleet page deadline and ease of maintenance
- Changed workshop jobs to take their own time, whatever the gearbox
- Changed the high-voltage repairs and overhauls of electric vehicles to the dealer only
- Changed jerricans to 20 L instead of 25 L
- Changed drums to 200 L (Motorex), 205 L (FUCHS) and 208 L (Motul)
- Added drums sold two to a pallet
- Improved the look of cans and drums, the fill display, the container info box and HUD weight card
- Adjusted the grease points of implements to follow how each one is built
- Debug window: three views browsed with the mouse, and a setting of its own for the detailed log
- Removed the development console commands except those for breakdowns, wear, services and greasing
- Adjusted the volume, range and cabin muffling of the RMS sounds
- Improved texts and translations of the engine oil message and workshop messages
- Improved the performance of workshop menus, exhaust effects and resale price updates
- Removed PTO shaft wear on mounted implements raised with the PTO turning
- Added the production years of the Tony 10900 TTR and Faresin Leader PF 2.26
- Changed failing glow plugs to no longer light the preheat lamp
- Changed a failed preheat relay to flash the preheat lamp for a minute after ignition
- Removed the engine lamp and fault code of a failed starter relay
- Changed the starter to wear out when overheated instead of stopping and breaking at 30 s
- Changed harvester engine load to follow the harvest power, the engine pulling down past full load
- Changed harvesting part wear to count all the material each crop sends through

#### Fixes

- Fixed the engine temperature set with Easy Development Controls being discarded at once
- Fixed faults and worn parts ticked in Diagnostic and Estimate on multiplayer servers
- Fixed the estimate of a running procedure on multiplayer servers
- Fixed workshop orders overlooking fluids already in the workshop area
- Fixed empty fluid containers staying behind when emptied by another mod or the console
- Fixed the Condition card showing replaced parts as failed or worn
- Fixed the recommended maintenance leaving the transmission oil due after an engine oil change
- Fixed grain headers asking for the daily greasing of a PTO shaft
- Fixed mobile and personal workshops refusing Complete inspections of machines without a controller
- Fixed mobile and personal workshops refusing electrical repairs on machines without a controller
- Fixed the work in progress at the workshop hidden by a disconnected battery or a broken engine
- Fixed a machine at the workshop able to crank with a broken-down engine
- Fixed the trolley charger stopping its charge while the machine is in the workshop
- Fixed tools put away on the trolley returning to Hand Tools after a dedicated server restart
- Fixed the trolley charger and diagnostic tool not reaching long machines
- Fixed sold or returned machines staying on the fleet page for a few seconds
- Fixed the workshop not refilling the fluid lost by a leaking radiator, head gasket, pump or cylinder
- Fixed inspections sometimes missing failing glow plugs
- Fixed preheating drawing battery current with a failed relay or dead glow plugs
- Fixed a refused engine remap showing a general message instead of its reason
- Fixed metallic and matte paints shown as glossy in the workshop colour picker
- Fixed a full particulate filter that no repair or overhaul could clear, even by replacing it
- Fixed temporary repairs with a warranty fault not yet showing being wrongly refused or accepted
- Fixed an error on the Technical Record page with repairs logged by older versions
- Fixed a second PTO turned on after the first counting as engaged at high revs

### v1.0.0.0-beta.2

- Added the required tractor power to the implement cards of the fleet page
- Added engine remapping at the dealer
- Added a Maintenance shop category for the RMS oils, coolants, grease and hand tools
- Added engine oils by machine from Motorex, Motul and FUCHS: an engine with AdBlue or a particulate filter needs an oil made for it, or its oil change comes up to twice as early
- Added ash in the particulate filter: regenerations come more and more often, until the full filter holds the engine back and needs a workshop cleaning
- Added preventive replacement of the worn parts found by the last complete inspection
- Reworked wear and breakdowns: new machines rarely fail, old or mistreated ones far more often, and overheating, a starter held too long or a PTO shaft bent too far breaks the part
- Reworked low fluid levels: below the MIN mark, slopes make the pump draw air, flicker the oil light and damage bearings or pumps; the pre-shift check names the low fluid and no longer mistakes a dirty air filter for the radiator
- Reworked the warranty: covered faults are repaired as Standard with original parts, misuse and aftermarket or used parts are refused, and the quote shows why
- Reworked part quality: the cards show a used part's wear, origin and factory warranty, and a cheap maintenance can fit a defective filter
- Reworked repair methods: Standard replaces the failed part and what it damaged, Advanced also rebuilds the engine or cylinder head with the worn parts around it, Temporary fits no part
- Reworked the quote: the same detailed quote on every workshop page, with labour, parts, warranty and the worn parts found by the last inspection
- Reworked greasing: only real work counts, machines due show in the fleet alerts, self-propelled balers, wood chippers, MacDon headers and onion planters are greased, and flatbed trailers no longer as bale loaders
- Reworked starting: a flat battery can start on the charger's starting aid or on jumper cables, and other players hear a hard start in multiplayer
- Reworked the battery trolley: it stands on its own brakes, and entering it no longer causes an error with some driving mods
- Reworked the harvesting parts of self-propelled harvesters: wear follows the crop taken in, an overload lights the warning and slows AI workers, a broken straw chopper no longer stops the harvest, and Realistic Harvesting now takes effect
- Improved the workshop counts: the summary shows the maintenances done, and a cancelled overhaul no longer counts as done
- Fixed a machine left running shutting off on its own when the player is far away
- Fixed AI workers and Courseplay pushing against an obstacle: after 20 seconds without moving they stop as blocked
- Fixed the engine temperature jumping when getting back into a running machine with some dashboard mods
- Removed the jobs chained at the workshop: order the repair or overdue maintenance from a job's results

### v1.0.0.0-beta.1

- Reworked machine production years and their period equipment
- Added the model launch year to the shop
- Added engine oil change intervals that follow the machine's era
- Added engine remapping by a tuner at the farm or mobile workshop
- Added an instant setting for engine remapping
- Reworked the workshop, the fleet page, the settings page and the other RMS screens
- Reworked the colours and limits of the dashboard lamps, and the limits of the inspection report and the overhaul advice
- Replaced the sounds of the starter, worn brakes and the jumper cable clamps
- Added a single-press engine start for every engine
- Added grease cartridges for the grease gun
- Reworked greasing with the grease points of each machine
- Added greasing of implements and their PTO shafts, shown in the fleet page
- Added the harvesting parts of self-propelled harvesters, worn by the work they do, with crop losses, blockages and stops as they wear, a stop or a blockage sounding the cab alarm
- Added the renewal of worn harvesting parts to the preventive service, their parts billed
- Added the harvesting effort measured by RMS itself when Realistic Harvesting is not installed
- Added integration with Realistic Harvesting (version 1.6.5.0 or higher), sharing the harvesting effort and the wear of the harvesting parts
- Added spark plugs to methane engines, changed during services, misfiring once overdue
- Reworked the breakdowns of each machine type, without the parts a machine lacks and with the names of its real parts
- Fixed farms contracting for another being unable to use its trolley, charger and fluids, as the game allows
- Removed the raised fill type limit, which the game itself raises to 1023 since patch 1.25.1.0
- Fixed the buttons of the settings page
- Fixed AI workers, Courseplay and AutoDrive wearing the machine by working it cold, hitting obstacles or spinning their wheels on the spot
- Fixed breakdowns and worn parts of lamps missing from the machine
- Fixed the committed cost of a running service showing 0 in multiplayer
- Fixed the finish time of a running service jumping back and forth by a minute when time is sped up
- Fixed the most powerful Stage V machines having no particulate filter
- Fixed machines bought in another colour without paying for the paint
- Fixed the vehicle configurator changing an owned machine's colours without charging the repaint
- Fixed hard starts with the game's automatic start and the GIANTS Ignition Key
- Fixed cars with a flat battery not starting on jumper cables in the cold
- Fixed the jumper cable clamps held off the left hand
- Fixed the wheel slip following the 4WD switch instead of the front axle after a 4WD engagement failure
- Fixed the differential lock not holding a spinning wheel in 4WD, and only partly in 2WD
- Fixed the PTO dropping out without a warning in single player
- Fixed engine stumbles no longer cutting the power after a while
- Fixed the unsteady idle of failing injectors, fuel pumps and spark plugs not worsening with the fault
- Fixed lights staying in a random state after a wiring fault made them flicker
- Fixed worn powershift packs sometimes never engaging the gear asked, or driving it at the ratio of the previous gear
- Fixed PTO drops that sometimes did not happen
- Fixed gears thrown out by worn synchronizers and refused shifts ending too early
- Fixed variator pressure drops ending too early
- Fixed the cold idle of failing glow plugs jumping instead of swinging
- Fixed engine stumbles switching the cruise control back on after the driver turned it off
- Fixed worn brake discs only squealing at their last stage
- Fixed implements on a leaking lift valve dropping at full speed instead of sinking slowly, and the lower key raising them meanwhile
- Fixed beacons and turn signals still working with the battery disconnected or dead, and never draining the battery
- Reduced the range for taking the charger trolley

### v0.13.0.1

- Fixed the game freezing while loading a savegame with some mods that switch a machine's lights

### v0.13.0.0

- Reworked breakdowns to follow the wear of individual parts, with gradually worsening symptoms
- Added particulate filter regeneration and AdBlue faults on modern diesel engines
- Reworked cooling and added an optional reversible fan for radiator cleaning
- Reworked hydraulic wear to account for the weight being lifted
- Added previous maintenance history to used machines in the shop
- Reworked resale values based on age, operating hours and mechanical condition
- Reworked repair and fluid prices
- Improved identification of fluid cans and drums by product in the game
- Reworked the warranty: 24 months, extensions at purchase and 12-month cover for dealer-fitted parts
- Removed Premium parts; original parts are no longer defective, and aftermarket and used parts are defective far less often
- Added the origin of used parts: the repair card shows the hours of the machine they come from, which sets their wear, and a 3-month warranty on the part
- Improved the RMS menus, dashboard and inspection reports
- Added a diagnostic tool for reading fault codes, available as an option on the Telwin trolley
- Reworked breakdown messages to suit the machine's onboard equipment
- Removed fuel and hydraulic filters from the pre-shift check
- Changed mobile and farm workshops to require the diagnostic tool for electronic work
- Reworked Debug Mode
- Reworked the models of the air blower, grease gun, jumper cables and charger trolley
- Reworked battery charging to follow the current the battery accepts
- Added tool storage on the charger trolley
- Reworked breakdown sounds
- Reduced engine oil consumption on healthy engines
- Fixed RMS menus taking the colours of mods that recolour the HUD
- Fixed machines sold in multiplayer returning to the used offers without their faults and wear
- Fixed the player falling behind the charger trolley while pushing it
- Fixed the hydraulics wearing and heating up while a header follows the ground on its own
- Fixed faults remaining on a part a machine no longer has after changing its configuration
- Fixed the PTO and steering wearing faster when an AI worker engages the PTO at high revs or steers at a crawl
- Fixed petrol engines asking for preheating

### v0.12.0.0

- Simplified the reliability and ease of maintenance ratings
- Renamed the maintenance levels after their interval in hours and added deadlines in hours or months
- Vehicle service intervals now follow the Maintenance spacing setting
- Repair time and labour costs now depend on the work and its access
- Mobile workshop restrictions now depend on the selected work, with reasons shown for refusals
- Improved the RMS screens: reworked Mechanical Dashboard, side-by-side work orders with a detailed quote, wear in the inspection report
- Reworked engine and oil temperatures
- Reworked wear under heavy load: reduced during normal driving and progressive at low RPM
- Changed engine overheating protection to reduce power in two steps
- Removed manual temperature settings
- RMS settings are now saved only in the current savegame
- Added support for electric vehicles
- Added an odometer with a resettable trip meter
- Reworked the parking brake and its sounds: automatic or manual depending on the machine, without a global setting
- Removed the Drivetrain Stress Damage setting; damage still applies
- Changed Enhanced Vehicle compatibility: RMS now manages the drivetrain, parking brake and odometer
- Improved damaged steering behavior
- Added chassis damage from collisions
- Changed chassis, electrical and hydraulic wear on rough ground
- Fixed excessive chassis wear when manoeuvring at low speed with the wheels turned
- Reworked batteries, alternators and starters to match each machine's 12 or 24 V system
- Removed manual battery and alternator settings
- Changed hard starts and starter sounds: an emptying battery and a cold engine slow the starter, and a diesel cranked too slowly no longer fires
- Added a battery disconnect switch for vehicle storage
- Changed the charger: automatic charging, fast charging and starting aid
- Fixed worker lights staying on while waiting with the engine stopped
- Added fluid cans poured by hand into the machine you aim at, with a level gauge and sounds
- Changed the workshop Top up: now at the dealer only, fluid cans do it on the farm
- Fixed fluid transfers refused at the ends of long machines
- Added a battery drum pump: fit it on a 200 L drum and fill machines through its nozzle and hose
- Removed battery recharging from workshop services; use the charger
- Added fuel and hydraulic filter clogging: faster on the fuel reserve or under hydraulic work, new filters at every service
- Changed the visual inspection and mobile maintenance: they no longer find electronic faults, which need a diagnostic tool
- Removed labour costs from maintenance in the farm workshop: you pay the filters and use your own fluids
- Changed the last maintenance level: valve, injector and thermostat checks now relieve the engine, fuel system and cooling only
- Removed the Reset Fleet button; a Vehicle Lifespan change applies from then on and vehicles keep their condition
- Added maintenance included in the lease: the dealer and the mobile workshop service a leased vehicle free of charge; with Extended Leasing the return window shows the deposit refunded
- Changed engine oil consumption to that of real diesels: a healthy engine worked hard needs a top up late in its service interval, a worn one far more often; the oil lamp now lights only when the oil runs critically low
- Raised the game's limit of 255 fill types to 511: large maps and long mod lists keep all their products
- Fixed fluid cans and drums coming out of a bale and pallet storage full, and drums shown as 5 L cans to players on a server
- Fixed 200 L drums standing above the ground and above the forks of a forklift

### v0.11.0.0

- Added the Telwin Doctor Charge 155 Connect on a trolley for 800 €: recharge a battery while you work or select START to help start a vehicle. Charging follows the game's time speed
- Removed the System Stress Rate setting and its console command
- Removed the Passive Wear setting
- Removed the Smoke Intensity setting
- Removed the Plume Detail setting
- Reworked the exhaust smoke into a realistic plume that rises higher under load and drifts with the wind
- Added white exhaust vapour in cold and damp weather
- Removed the Park Vehicle During Maintenance setting
- Removed the Warranty setting; dealer warranty now covers standard repairs with original parts and required fluids under 12 months and 20 hours
- Removed the Procedure Duration Multiplier setting
- Removed the Procedure Price Multiplier setting
- Removed the Clogging Speed setting; radiator and air filter clogging now follow the game's dirt speed independently of the RMS service interval
- Removed the Differential Lock Release Speed setting; the lock now releases above 10 km/h
- Removed the Pre-shift Check Duration setting; the check now lasts as long as its sound
- Removed the Grease Consumption Rate setting; grease now drops 5% per operating hour
- Removed the AI Overload and Overheat Control, Stop AI on Critical Overload, Contract Vehicle Protection, AI Sensitivity and AI Minimum Speed settings; every AI worker now drives with care on its own
- Added Repainting to the workshop: repair paint damage or choose new colours, including through dealer configuration at the RMS repaint price
- Added separate instant completion settings for maintenance and repair, repainting, and mechanical overhauls
- Fixed the issue preventing vehicles from starting with the GIANTS Ignition Key
- Reworked overhauls for predictable results: Partial and Standard bring systems into good condition; Full restores them to like new
- Added compatibility with FS25_mobileWorkshop: inspections and repairs can now be started from its mobile workshop
- Improved the workshop, inspection report, and maintenance log interfaces
- Simplified maintenance deadlines, now shown in whole hours
- Fixed double charges when using farm-owned fluids for workshop top-ups
- Fixed some modded trucks and machines being ignored by RMS
- Fixed an empty hydraulic oil circuit that could never be refilled on some cars and utility vehicles; they no longer have hydraulics in RMS
- Fixed a full overhaul being undone when the save was reloaded
- Fixed parked machines missing from the RMS fleet list for players joining a server
- Fixed some modded cars clogging their radiator and air filter on the road
- Fixed grease and fluid leaks draining far too fast with the Ingame Time Operating Hours mod
- Removed RMS Reliability and Ease of Maintenance ratings from the shop for machines RMS does not track
- Added to the Other Vehicles tab why each vehicle is left out of RMS, with a button to include or exclude it
- Rebalanced fluid capacities to match the size of each machine's engine
- Added a line-by-line bill and the cost per operating hour to the Technical Record
- Added a single transmission and hydraulic oil to most tractors, as in reality; Fendt, Valtra and Lindner keep two separate oils
- Added a maintenance schedule set on the Maintenance Interval: every service changes the engine oil, every second one the transmission and hydraulic oil, every tenth one the coolant; the vehicle info box names the maintenance that is due, the workshop opens on it, and each level says what it changes
- Removed the Minimal maintenance; the workshop Top up refills the fluids
- Fixed fluid barrels arriving empty on maps and mod lists that add many products; barrels no longer depend on the game's fill types. Fluid containers already present in a save will disappear after the update; new ones must be purchased.
- Fixed the vehicle value in the RMS workshop showing 10% more than selling from the menus pays; it now matches the RMS fleet list
- Reworked workshop prices: inspections, maintenance, repairs, overhauls and repainting now cost real dealer prices sized on the machine and scaled by the Economic Difficulty, instead of a share of its price and age; the maintenance bill shows labour and filters
- Reworked the vehicle value: it now falls with the hours run against the Vehicle Lifespan, then with age; an overhaul restores condition but does not reset age or operating hours
- Changed the default Maintenance Interval from 5 to 10 hours
- Fixed the noises of worn bearings, vibrations and seized wheels no longer changing with speed above 15 km/h
- Fixed the pre-shift check sound not playing on a parked machine
- Fixed the breakdown noises of an idling machine going unheard by other players on a server
- Fixed AI workers, Courseplay and AutoDrive stopping in the field under a heavy load, even without overheating
- Reworked the AI worker's driving: it slows down while the machine is overloaded, never below 5 km/h, and picks its pace back up once the load eases
- Fixed the player's cruise control speed being replaced by the machine's top speed after an AI worker's job
- Reworked PTO wear: engaging it at high engine speed, engaging it often, running it with the implement raised and overloading it now strain it
- Fixed fluid transfers from a container sometimes needing several key presses to start
- Added the choice of the circuit to fill, then of the fluid to pour, when several are possible

### v0.10.0.0

- Reworked used vehicles: condition follows the selected vehicle lifespan, hidden faults can exist at purchase, and reliable brands reduce the risk
- Added physical engine oil, coolant, transmission oil and hydraulic fluid: nine purchasable products in 5, 25 and 200 L containers, manual transfer, contamination and workshop stock; transmission oil leaks can drain the circuit
- Reworked the pre-shift check and workshop fluid service: go or no go verdict, next service, four level gauges and a Top up procedure charged by the missing volume
- Reworked air filter servicing: dusty work clogs the filter, the air blower only cleans it partly, washing does not clean it, and workshop maintenance replaces it; hand tools also reach further
- Added exhaust smoke driven by vehicle age, engine wear, load and active faults, with a local detail setting for each player
- Added tractor drivetrain management: 2WD, 4WD and AUTO modes, differential locks, an automatic parking brake and wind-up wear; Enhanced Vehicle takes over the functions it manages
- Expanded the HUD with tractor, towed and combined mass, dashboard indicators, and separate engine and transmission thermal alerts
- Added automatic diesel preheating in cold weather, with a four-stage glow plug breakdown
- Reworked transmission thermal wear: temperature responds to the pump, power take-off and heavy low-speed work; cold oil progressively increases wear only under real driveline load; CVT gearboxes can suffer thermostat failure
- Rebuilt hydraulic wear and breakdowns around actual machine capability, pump operation, lifted mass and vibration
- Added a dedicated power take-off system with drive coupling, output bearing and engagement control breakdowns
- Rebalanced mechanical wear: radiator clogging reduces cooling, cooling wear requires an engine above target temperature, cold-engine wear requires high load, turbo wear applies from 75 hp, steering follows angle and axle load, and lubrication covers every non-road machine
- Reworked vehicle eligibility and non-player vehicles: supported motorized machines are classified by capability, AI workers cause normal wear, and contract machines show hours without wearing down
- Improved idling: an unattended running engine now consumes fuel
- Added a global settings profile for new savegames and a fleet reset based on the selected vehicle lifespan; removed the thermal sensitivity, warm-up boost and cooling slowdown settings
- Removed the work process system, harvest wear and the unloading auger breakdown; production years are now resolved internally without Vehicle Years
- Reworked the workshop, inspection, report, maintenance log and leased-vehicle return interfaces; simplified the on-foot vehicle info box to condition and next service
- Expanded tutorial tips for the fluid, smoke, drivetrain, parking brake and thermal systems
- Added 12 languages (27 total) and improved existing translations

## Support

- [GitHub Issues](https://github.com/Squallqt/FS25_RealisticMechanicalSystems/issues)
- [GitHub Discussions](https://github.com/Squallqt/FS25_RealisticMechanicalSystems/discussions)
- [Ko-fi](https://ko-fi.com/squallqt): entirely optional. The mod stays free for everyone, and a donation gives no early access, priority or special request.

## License

Copyright © 2026 Squallqt. All rights reserved.

This project is proprietary and is not distributed under an open-source license. Downloading an official release to play with it in Farming Simulator 25, in single player or multiplayer, is permitted. Copying, modifying, converting, redistributing, reuploading, commercializing, or reusing any part of this project requires prior written authorization.

See [LICENSE](LICENSE) for the complete terms.
