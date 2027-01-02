# Changelog

## v1.0.0.0-beta.6

### New Features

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

### New Shop Items

- Added a 200 l compressor
- Added a tyre inflation kit
- Added a tyre plug kit

### Changes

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

### Fixes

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

### Info

- RMS settings are reset to default with this version
- Existing breakdowns may advance by one stage when a savegame is loaded for the first time
- Load and save each savegame once with this version before installing the next one

## v1.0.0.0-beta.5

### New Features

- Diagnostic tool: live readings, maintenance and vehicle data, repair times and a full report
- Diagnostic tool: troubleshooting by fault code or symptom, component tests, filter regeneration
- Diagnostic tool: ten more controllers and their faults, Jaltest screens, licence in game days
- Added dashboard lamps for gearbox, PTO, 4WD, diff lock, brake, air filter, fan and hydraulic faults
- Added a dashboard screen to 1996-1999 CVT tractors and a gearbox oil lamp to older powershifts
- Fleet page: implements with grease points can be excluded from RMS, no Enter button on implements

### New Shop Items

- Added a tow bar, and the diagnostic trolley to the shop's Maintenance category

### Changes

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

### Fixes

- Fixed wrong fault codes, faults found too early, and a barely late service refusing the warranty
- Fixed a physical ignition key stopping a running engine or retrying the start endlessly
- Fixed derated engines revving past their cap and losing the brakes with an automatic gearbox
- Fixed cans and cartridges falling through heaps, the AdBlue drum whitening in snow, a shop error
- Fixed exhaust smoke of joined players ignoring roofs or staying sheltered outside
- Fixed texts cut or shrunk in their boxes in several languages

## v1.0.0.0-beta.4

### New Features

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

### Changes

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

### Fixes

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

## v1.0.0.0-beta.3

### New Features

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

### New Shop Items

- Added TotalEnergies AdBlue 10 L can, 208 L drum, alone or two to a pallet, and 1,000 L tank

### Changes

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

### Fixes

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

## v1.0.0.0-beta.2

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

## v1.0.0.0-beta.1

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

## v0.13.0.1

- Fixed the game freezing while loading a savegame with some mods that switch a machine's lights

## v0.13.0.0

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

## v0.12.0.0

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

## v0.11.0.0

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

## v0.10.0.0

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
