<p align="center"><img src="art/simpletune_logo_dark.png" alt="SimpleTune" width="520"></p>

# SimpleTune

A BeamNG.drive mod for engine swaps and simple tuning, in one in-game window (F4).

**Version 1.2.0 · built and tested on BeamNG.drive 0.41.0.0 · Windows**

## Read this first: how this mod was made

SimpleTune is **vibe coded**. Every line of code, every comment and every text in
this repository, including this README, was written by an AI model:
**Claude Fable 5.2** (`claude-fable-5-2`) by Anthropic, working in Claude Code. The Dyno
page and the test tools of version 1.2.0 were written by its sibling **Claude Opus 5.6**
(`claude-opus-5-6`).

- The human author ([@Johkuuu](https://github.com/Johkuuu)) directed the work in plain
  language: what to build, what to change, what felt wrong. The author did not write
  the code and has not reviewed it line by line.
- No human has done a code review. The AI model has reviewed its own code, and automated
  tests (`tools/tests`) drive the running game through the features. One of them goes through
  every page, slider and kind of swap in every vehicle of the game.
- Testing was done in two ways. The same AI model tested inside the running game:
  clicking through the window, reading values back from the game and reading the
  game's log. That covers whether a feature does what it was built to do. The author
  tested the features all along by playing: driving with them and telling the model
  what felt wrong. That play testing was informal, not a test plan.
- It was built over two days (17 and 18 December 2026) and tested on one PC, one
  game version. Support for other mods came later, see Known limits for what was tested.

Treat it as an experiment that works on the author's machine. It may break with a
game update. Use it at your own risk and expect bugs.

## What it does

It works on the game's own vehicles and on vehicles from other mods, as far as those are
built like the game's. The mod ships no models, sounds or vehicle files. It reads the
vehicle files of the game and of your active mods to find engines and parts.

The window opens on Quick Tune. The menu has six categories. Engine holds the pages Engine Swap, Parts & Boost,
Quick Tune, Launch & Boost and Dyno. Drivetrain holds Drivetrain and Gearbox Swap. Handling
holds Tires & Grip, Suspension & Brakes, Steering and Weight & Aero. Live Data, Presets and Settings are one
page each.

| Page | What you can do |
|---|---|
| Engine Swap | Put any combustion engine of the game (155 on 0.41) or of your other mods into any car with a combustion engine. Engines from mods are marked "(mod)" and can be hidden with one switch. The vehicle files are scanned once and cached; after a change to your mods only the changed ones are read again. |
| Parts & Boost | Fit the engine parts the game offers for that engine (turbo, supercharger, intake, ECU, internals, exhaust, radiator, oil pan, nitrous). Adds a Straight Pipe exhaust option, a Custom Turbo Manifold that takes any turbo of the game or of your mods and a Belt Supercharger Kit that takes any supercharger. Both kits fit any combustion engine and can be used together (compound charging). |
| Drivetrain | Fit the car's own gearboxes, differentials and final drives. A gearing slider for all gears at once, a ratio slider for every forward gear with the speed that gear reaches, and on cars with two motors a front/rear power split. On electric cars also the motors. A differential that gets no drive (for example the front one behind a rear-wheel-drive transfer case) is removed and hidden, and fitted again to match the other one when it gets drive back. |
| Gearbox Swap | Put any gearbox of the game or of your other mods into any car with a combustion engine: manual, automatic, dual-clutch, sequential or CVT. The car keeps its own axles, and its own clutch or torque converter if the new gearbox takes the same kind. |
| Tires & Grip | Tire type, wheels and tires, plus grip and pressure sliders. |
| Suspension & Brakes | Stiffness, damping, sway bar and ride height per axle, brake force, brake balance, handbrake, presets (Comfort, Sport, Track, Drift, Off-road), and the car's own suspension and brake parts. |
| Steering | The game's own wheel alignment settings (toe, camber, caster and so on) within the game's limits, and the car's own steering parts. |
| Weight & Aero | Body weight, weight balance, downforce, air resistance, and the car's own body parts that matter for them. |
| Quick Tune | Power, rev limit, limiter drop, boost and an Indestructible engine option. Electric cars get their own set (power, motor braking). |
| Launch & Boost | Launch control: holds the engine at the revs you choose while the car stands still with the brake or the handbrake on and the throttle down, until you let go of the brake. Turbo boost per gear: how much of the boost each gear gets, for example less in 1st and 2nd against wheelspin. Combustion engines only, and the boost needs a turbo. |
| Dyno | The engine's power and torque over its revs, with the stock car as faint lines behind them and the gain in numbers. A line follows the engine's revs while you drive. Calculated from the game's own engine data at full throttle and full boost, before losses in the gearbox and axles. Nitrous and turbo lag are not included. |
| Live Data | Round gauges with what the engine does right now: revs, power, torque, boost, throttle, engine load, coolant, oil and exhaust temperature, and fuel. Electric cars show revs, power, torque, throttle and battery. The values are the game's own simulation; power is torque times revs at the engine, not at the wheels. The game does not simulate the air-fuel ratio, so there is no gauge for it. Click a gauge to pin it to the screen: it stays while driving, also with the window closed, and can be moved and resized. |
| Presets | Save and load complete builds: engine, parts and all settings. "Share" turns a saved build into a short text code (about 500 to 1000 characters) to share in a chat or on a forum, and "Paste build code" adds a build somebody else has shared. |
| Settings | Units for pressure (psi, bar, kPa, inHg), power (hp, bhp, kW), torque (Nm, lb-ft), weight (kg, lb), temperature (°C, °F, K) and length and speed (metric, imperial). Each one follows the game's own unit options, marked "Game" under the unit, unless you pick another. The info texts use them too. Saved in `settings/simpleTune/settings.json`. |

Every setting has a small info icon that explains it. The window has a flat, dark grey look with one orange accent color.

Sliders work while driving. Changing a part or an alignment value rebuilds the car on
the spot, which also repairs it.

## Screenshots

![Engine Swap: the engine list with a V10 chosen for an ETK 800](art/screenshots/engine_swap.jpg)

| | |
|---|---|
| ![Parts & Boost with the Custom Turbo Manifold](art/screenshots/parts_boost.jpg) | ![Quick Tune with a warning about too much torque](art/screenshots/quick_tune.jpg) |
| ![Suspension & Brakes](art/screenshots/suspension.jpg) | ![Live Data while driving](art/screenshots/live_data.jpg) |
| ![Three gauges pinned to the screen](art/screenshots/pinned_gauges.jpg) | ![Presets with a shared build code](art/screenshots/presets.jpg) |

The snow in the pictures is not part of SimpleTune. It comes from the mod
[Snow Anywhere!](https://www.beamng.com/resources/40297/) by duckstz.

## Install

Pick one of the three. Use only one at a time: two copies of the mod get in each
other's way.

- **BeamNG mod repository.** Press Subscribe on the
  [SimpleTune page](https://www.beamng.com/resources/simpletune.40837/) or find it in the
  game's own mod list. The BeamNG team checks every version before it appears there, so
  it can be behind the newest one for a while.
- **GitHub release.** Download `simple_tune.zip` from the
  [latest release](https://github.com/Johkuuu/SimpleTune/releases/latest) and put it,
  still zipped, into the `mods` folder of your BeamNG user folder. New versions usually
  appear here first. Nobody but the author and the AI model has looked at a version at
  that point: the mod never contains anything harmful, but the safest way is to wait for
  the version the BeamNG team has checked.
- **From source.** Download this repository (Code → Download ZIP) or clone it, and put
  the folder into `mods/unpacked/`, so that you get `mods/unpacked/simple_tune/lua/...`.

The user folder is usually `%LOCALAPPDATA%\BeamNG\BeamNG.drive\current`. Then start the
game, load a map and press **F4**.

**F4**, **Esc** or the X in the corner closes the window. While a list is open, Esc closes that first. Both keys can be changed in the
game's controls (search for "SimpleTune").

To remove it, unsubscribe, or delete the zip or the folder. The mod writes three files of its own outside it:
`settings/simpleTune/setups.json` (your saved builds),
`settings/simpleTune/settings.json` (the Settings page) and
`temp/simpleTune/partsIndex.json` (the parts cache), all in the user folder. If saved
builds can't be read, a copy of `setups.json` is kept next to it before it is written again.

## What is simplified or made up

Some effects are not taken from the game or from measurements. They are estimates the
AI model chose, and they are stated here so nobody mistakes them for data.

- **Straight Pipe power.** It gives back 60 % of the torque the fitted exhaust costs
  in the game, never more than 10 %, and keeps a minimum loss. An engine without boost
  loses 2 % at low revs. Typical result: about +2 % without a turbo, about +7 % with
  one. The split and the limits are the model's choice, based on general knowledge,
  not on sources that were looked up.
- **Straight Pipe sound.** The pipe ends are opened and the game's exhaust equalizer
  is changed. No recording is replaced. How loudness and rasp follow the revs comes
  from published measurements of a 1.5 l four cylinder with an open pipe and with its
  silencers ([Moustafa 1989](https://journals.ekb.eg/article_25871_00df6c1bb8333f1ae745727c083791c3.pdf)):
  silencers take away more the higher the revs, more from the high tones than from the
  low ones, and above 60 % load the loudness hardly changes. Where the pipe booms comes
  from the quarter waves that fit in a pipe closed at the valves, with measured gas
  temperatures ([van der Walt 2002](https://eprints.soton.ac.uk/465030/1/905545.pdf)).
  Those are measurements of single engines, read from scanned papers and used for every
  engine with the revs scaled to its rev limit. The game's own silencers are about
  half as strong as the measured ones, so every amount is taken at 0.45: up to 6.4 dB
  louder than the engine's own recording, which is above the limit the game sets
  itself, and up to 6.9 dB more rasp. The rasp that is left without load, the drop
  when coasting, the firing pulses, the size of the boom and what a turbine takes away
  are chosen, not measured.
- **Straight Pipe and turbo.** 12 % more turbine drive, which is an estimate. The
  whistle is up to three times as loud, most under load, and comes in earlier, so that
  it is heard over the exhaust. That is a choice, not physics.
- **Custom Turbo Manifold and Belt Supercharger Kit.** Neither exists in the game.
  The turbo's or supercharger's data is copied from its own car and linked to the
  current engine in memory when the car is built. Nothing is added to the car's looks
  or weight, and the unit is not linked to any crash damage. The game's turbo follows engine
  speed, not gas flow, so its map is stretched to the engine's rev range (between 0.4
  and 2.5 times) and engine size plays no part. A supercharger keeps its pulley ratio.
  Nine turbos get their boost from their own car's computer: they are given half of
  what their compressor can do, which is the model's choice. With both kits fitted
  the game multiplies the two effects. The resulting power can be far beyond what the
  engine is built for. The radiator is upgraded to go with it, by a simple rule and without
  a part you can see.
- **Engine swaps.** The engine's data is replaced in memory when the car is built.
  Its looks do not change: the car keeps its original engine model. Cooling and gearing
  are adapted with simple rules. An automatic car gets a smaller torque converter if its own
  one is too big for the new engine: a truck's would stall a small one. A rally car's
  anti-lag is taken out while the engine in it has no turbo.
- **Weight of a swapped engine.** The car gets heavier or lighter by the difference
  between the two engines, in the place where it has its own one. The weights are the
  game's own: the engine block and what is part of it. The turbo, intake, exhaust and
  gearbox parts are not counted, the car keeps the weight of its own. The springs that
  hold the engine follow its weight where the game's physics need it, and a heavier
  engine gets stronger mounts. Engines of
  traffic cars and of some mods don't say what they weigh, and the car's weight then
  stays as it is.
- **Gearbox swaps.** The gearbox's data is replaced in memory when the car is built, and
  the game's own simulation of that gearbox runs from then on. The gearbox's weight and
  looks do not change, and a gear lever of the wrong kind stands still. A clutch or torque
  converter that has to come along is matched to the engine with simple rules the model
  chose: the game's usual strength for this engine, the car's own flywheel, and a
  converter size that lets the engine reach 28 to 55 % of its redline at a standstill.
  The gearbox shifts the way it does in its own car, but at revs that suit this engine.
- **Gear ratios.** The gearbox of the car really gets the new ratios, also a gearbox you
  could not change like this in real life, and while driving. Where a step between two
  gears gets bigger, an automatic gearbox shifts up later, so that it does not shift
  back down at once. Reverse stays stock.
- **Launch control.** It uses the second rev limiter the game's engines already have for the
  two-step of drag cars, and works in cars that don't have the part. With the handbrake it also
  presses the brake for you, and if you stand on the brake in reverse in the arcade shift mode
  it picks a forward gear. It does not control wheelspin and it does not know the best revs: half
  of the rev limit is only where the slider starts. An automatic with a torque converter holds
  the revs only as far as its converter lets the engine rev.
- **Boost per gear.** The game's turbos can have a wastegate pressure for every gear, and a few
  cars come with that. SimpleTune sets it for any turbo. Peak output and the Dyno page always
  show full boost.
- **Suspension sliders.** They scale the car's springs, dampers and sway bars. The
  height in centimetres is approximate.
- **Body weight and balance.** Only part of the car's weight can be removed or moved
  before the game's physics becomes unstable, so the range depends on the car. The limit is a
  simple rule: no part of the body loses more than half of its weight or gets lighter for its
  springs than is usual in that car. If the physics become unstable anyway, SimpleTune puts the
  weight back to stock and says so.
- **Downforce.** It is added as plain forces on the body, not as real aerodynamics.
- **Presets on the Suspension tab** (including Drift) come from general setup
  practice. They were checked for applying correctly, not for lap times or feel.

## Known limits

- Tested on BeamNG.drive 0.41.0.0 only. The mod uses internal game functions and data
  that can change in any update. In a few places it reads the game's internal
  variables through Lua's debug library, which is fragile.
- Mods are made in many ways, so support for them is not a promise for every mod. It was
  tested with five popular vehicle mods from the BeamNG repository (Gavril Vertex NA2,
  2020 Hirochi CCF, 1994 ETK K-Series, 1980's Ibishu 300BX, Hirochi Prasu) and the
  Beam-Monsters Chassis Pack: every engine in them was fitted to an ETK 800, and one of
  the game's engines was fitted to each of the cars. Only a few of these combinations were
  driven, briefly and in a straight line. An engine that does not use the game's combustion engine, or that a
  mod names differently than the game does, is not found.
- A car with an engine, a gearbox or a kit from a mod needs that mod to stay active. Without it the
  car gets its own part back, and a saved build says which mod is missing.
- The game knows how much energy is in gasoline, diesel and kerosene. For a mod engine that
  runs on methanol or ethanol, SimpleTune fills in textbook figures. Any other fuel is
  treated like gasoline.
- Not tested in multiplayer (BeamMP), in career mode or together with mods that change the
  same things.
- Most features were tested on a handful of vehicles each, mainly the ETK 800,
  D-Series, SBR4, Covet, Piccolina and the electric SBR and Vivace variants. The
  Steering tab was tested on seven vehicles. Every turbo and supercharger was checked
  for being readable (248 units), but only a few were fitted and run, on the ETK 800
  with its own engine and a swapped V8.
- Combustion engines cannot be swapped into electric cars or the other way round.
- Gearboxes with a splitter or a high and low range behind them (five in the game, in
  trucks and the ATV) are not in the list. Electric cars keep their own gearing.
- A gearbox made for a very different car can gear the car far too short or too long. The
  gearing and gear sliders and the car's own final drives help with that.
- A build saved on one car model only carries the engine, its parts and kits, the engine
  tune and a swapped gearbox to another model.
- A build code holds the names of the parts and the slider values, not the parts
  themselves, so a build made with another mod needs that mod. It leaves out what
  SimpleTune doesn't change: paint, body panels, the frame, the dashboard and values set
  in the game's own tuning menu, except the wheel alignment. Parts for a slot that the
  other version of the car doesn't have are left out too, for example a wagon's roof load
  on a sedan.
- The game logs a warning that the mod's vehicle code is slow to load (about 0.2 s
  per vehicle spawn), and the same warning for several of its game-side modules after
  a Lua reload (0.05 to 0.3 s each).
- Not covered by testing: long drives, crash damage with tuned parts, trailers, heavy
  trucks with changed grip, how most changes feel on a wheel or controller.
- Windows only as far as anyone knows. Nothing in it is knowingly Windows specific,
  but it has never been run elsewhere.

## Code layout

About 16,100 lines of Lua in small files, one job each.

- `lua/ge/extensions/simpleTune.lua` and `simpleTune/`: the game-side code. Scanning
  and caching parts (`index/`), engine swaps (`swap/`), part lists (`parts/`), one
  module per tab, and the window (`ui/`, Dear ImGui). A file named `*Tab.lua` in
  `ui/` becomes a tab automatically.
- `lua/vehicle/`: the code that runs inside each vehicle and changes the engine,
  drivetrain, suspension, tires, weight, aero and exhaust while driving.
- `lua/ge/extensions/core/input/actions/` and `settings/inputmaps/`: the F4 and Esc keys.
- `scripts/simple_tune/modScript.lua`: loads the mod when the game starts.
- `tools/pack.ps1`: builds `simple_tune.zip` for the BeamNG mod repository from the
  last commit. Only `lua/`, `scripts/` and `settings/` go into the zip.

## License and credits

MIT, see [LICENSE](LICENSE). The license was picked as a common default for open
source; it covers this repository only.

BeamNG.drive is a product of BeamNG GmbH. This mod is not made, endorsed or supported
by BeamNG GmbH or by Anthropic. It contains no game files.

Bug reports are welcome in the issues. Fixes will most likely also be written with an
AI model.
