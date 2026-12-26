<p align="center"><img src="art/simpletune_logo_dark.png" alt="SimpleTune" width="520"></p>

# SimpleTune

A BeamNG.drive mod for engine swaps, gearbox swaps and simple tuning, in one in-game window. Press
**F4**, pick a page and change the car while you drive. Made for BeamNG.drive 0.41 on Windows.

| | Version | Where to get it |
|---|---|---|
| **Released** | **1.2.0** | [GitHub release](https://github.com/Johkuuu/SimpleTune/releases/latest) or the [BeamNG mod repository](https://www.beamng.com/resources/simpletune.40837/), once the BeamNG team has checked it there |
| **In development** | the next version | [what it has so far](docs/DEVELOPMENT.md) |

**Quick start**

1. Press Subscribe on the [SimpleTune page](https://www.beamng.com/resources/simpletune.40837/), or
   put `simple_tune.zip` from the [latest release](https://github.com/Johkuuu/SimpleTune/releases/latest),
   still zipped, into the `mods` folder of your BeamNG user folder ([where it is](#install)).
2. Start the game and load a map with a car.
3. Press **F4**.

**On this page:** [How it was made](#read-this-first-how-this-mod-was-made) ·
[Released: 1.2.0](#released-120) ·
[What it does](#what-it-does) ·
[Screenshots](#screenshots) ·
[Install](#install) ·
[What is simplified or made up](#what-is-simplified-or-made-up) ·
[Known limits](#known-limits) ·
[What comes next](#what-comes-next) ·
[Code layout](#code-layout) ·
[License](#license-and-credits)

## Read this first: how this mod was made

SimpleTune is **vibe coded**. **Claude**, an AI model by Anthropic, does the coding and has done
most of the work: it wrote every line of code, every comment and every text in this repository,
including this README. Other services have been used too, for example to analyze the code and the
mod as a whole.

- **The author** ([@Johkuuu](https://github.com/Johkuuu)) directs the work in plain language: what
  to build, what to change, what feels wrong. That has meant hours at the computer almost every
  day, researching things and working on the mod. The author did not write the code and has not
  reviewed it line by line.
- **Code review.** No human has done one.
- **Testing by Claude.** Claude tests inside the running game: it uses the window, reads values
  back from the game and reads the game's log. That shows whether a feature does what it was built
  to do. There are also automated tests (`tools/tests`), which drive the running game through the
  features. One of them goes through every page, slider and kind of swap in the vehicles of the game
  ([what it leaves out](#limits)).
- **Testing by the author.** The author has tested the features all along by playing: driving with
  them and telling Claude what felt wrong. That was informal, not a test plan.
- **One PC, one game version.** All testing in the game was done on the author's PC with
  BeamNG.drive 0.41.

The first version was built over two days (17 and 18 December 2026), and the work has gone on since
then.

Treat it as an experiment that works on the author's machine. It may break with a game update. Use
it at your own risk and expect bugs.

## Released: 1.2.0

**Version 1.2.0 is the released version.** This page describes it, pictures included. New in 1.2.0:

- **Gearbox Swap**, a new page: put a gearbox of the game or of your other mods into your car.
- **Launch & Boost**, a new page: launch control, and turbo boost set separately for each gear.
- **Dyno**, a new page: the power and torque curves of the engine, with faint lines for the car
  before you changed it.
- **A ratio slider for every forward gear** on the Drivetrain page, with the speed each gear reaches.
- **Weight of a swapped engine.** The car gets heavier or lighter with the engine you put in, and the
  engine list shows what each one weighs.
- **Better fitting.** The radiator is matched to the turbo and supercharger kits too, with or without an
  engine swap. After a swap a small engine gets a smaller torque converter if the car's own one would
  hold it down, and a rally car's anti-lag comes out when the engine has no turbo.
- **Safer body weight limits** for each car, so that the physics stay stable.
- **Easier lists of engines and gearboxes.** The search takes several words in any order, such as "etk i6",
  and only the list scrolls, so the buttons stay in view. Every page keeps its own scroll position.
- **Fixes**, for example for drive modes that lost their dampers and sway bars, a body weight that got
  lost when the car was rebuilt, and transfer cases that left an axle without a differential.

The full list is in the [release notes](https://github.com/Johkuuu/SimpleTune/releases/tag/v1.2.0).

**If you come from 1.1.0:**

- **Close the game before the update, or restart it afterwards.** A zip that is overwritten while the
  game runs can't be read until the restart, and a car that is already on the map keeps the old code.
- **Your saved builds and build codes still work.** A swapped engine in them can now change the car's
  weight too, so the car can drive differently. A build made with 1.2.0 loses its gearbox and its gear
  and launch settings in 1.1.0.
- **Two numbers can differ.** In many cars the body can't be made as light as before, and its weight
  can't be moved as far to the front or rear. An electric car with different motors can show a little
  less power, although it has not changed: the peak of all motors together is shown now, not the sum of
  each motor's own peak.

## What it does

SimpleTune works on the game's own vehicles and on vehicles from other mods, as far as those are
built like the game's. It ships no models, sounds or vehicle files. It reads the vehicle files of
the game and of your active mods to find engines and parts, and never changes them.

| Menu | Page | What you can do |
|---|---|---|
| **Engine** | Engine Swap | Put any combustion engine of the game or of your other mods into any car with a combustion engine. The simplified engines of traffic cars are listed only when you switch on "Traffic". Engines from mods are marked "(mod)". Switch off "Mods" to hide them. The search takes several words in any order. The list shows power, torque, weight and fuel, and the car gets the weight of the engine you put in. |
| | Parts & Boost | Fit the parts the game has for that engine: turbo, supercharger, intake, ECU, internals, exhaust, radiator, oil pan and nitrous. On top of those, SimpleTune adds a Straight Pipe exhaust, a Custom Turbo Manifold that takes any turbo and a Belt Supercharger Kit that takes any supercharger, from the game or from your mods. Both kits fit any combustion engine and can be used together. |
| | Quick Tune | Power, rev limit, limiter drop, boost and an Indestructible engine option. Electric cars have power, motor braking and an Indestructible motors option. |
| | Launch & Boost | Launch control: stand still, hold the brake and the throttle, and the engine holds the revs you chose until you let go of the brake. Turbo boost can be set separately for each gear. |
| | Dyno | The power and torque curves of the engine, on electric cars of the motors. Faint lines behind them show the car before you changed it. |
| **Drivetrain** | Drivetrain | Fit the car's own gearboxes, transfer cases, differentials, final drives, clutches and torque converters, on electric cars also the motors. A slider makes the whole gearing shorter or longer, and every forward gear has a ratio slider of its own that shows the speed the gear reaches. Cars with an adjustable center differential or a motor on each axle also have a front/rear power split. |
| | Gearbox Swap | Put a gearbox of the game or of your other mods into any car that has a combustion engine and a gearbox: manual, automatic, dual-clutch, sequential or CVT. The search and the "Traffic" and "Mods" switches work as on Engine Swap. |
| **Handling** | Tires & Grip | Tire type, wheels and tires, plus grip and pressure sliders. |
| | Suspension & Brakes | Stiffness, damping, sway bar and ride height per axle, brake force, brake balance and handbrake. Presets (Comfort, Sport, Track, Drift, Off-road), and the car's own suspension and brake parts. |
| | Steering | The game's own wheel alignment settings (toe, camber, caster and so on) within the game's limits, and the car's own steering parts. |
| | Weight & Aero | Body weight, weight balance, downforce and air resistance, and the car's own body parts that matter for them. |
| **Live Data** | Live Data | Round gauges for revs, power, torque, boost, throttle, engine load, coolant, oil and exhaust temperature, and fuel. Electric cars show revs, power, torque, throttle and battery. Click a gauge to pin it to the screen: it stays there while you drive with the window closed, and can be moved and resized. |
| **Presets** | Presets | Save and load builds: engine, gearbox, parts and all SimpleTune settings. "Share" turns a saved build into a short text code (about 500 to 1000 characters) for a chat or a forum, and "Paste build code" adds a build somebody else has shared. |
| **Settings** | Settings | Units for pressure (psi, bar, kPa, inHg), power (hp, bhp, kW), torque (Nm, lb-ft), weight (kg, lb), temperature (°C, °F, K), and length and speed (metric, imperial). Each one follows the game's own unit option unless you pick another. |

Good to know:

- **Info icons** explain every setting.
- **You only see what the car has.** An axle without a sway bar has no sway bar slider, for example,
  and one with leaf springs has no height slider.
- **Sliders** work while driving. Changing a part or an alignment value rebuilds the car on the
  spot, which also repairs it.
- **Drive modes.** Your damping, sway bar and boost settings stay when you change the drive mode of a
  car that has them.
- **Save a build to keep your work.** Slider settings that are not in a saved build are gone when you
  pick another car or close the game.
- **The first time** you open Engine Swap, Parts & Boost, Gearbox Swap or Presets, all vehicle files
  are scanned ([how long it takes](#tested-on-one-game-version)). The result is kept until the game or
  SimpleTune is updated. After a change to your mods only the changed files are read again.
- **The gauges** show the game's own simulation. Power is torque times revs at the engine, not at
  the wheels. The game does not simulate the air-fuel ratio, so there is no gauge for it.

## Screenshots

![Engine Swap: the engine list with a V10 chosen for a Hirochi Sunburst](art/screenshots/engine_swap.jpg)

| | |
|---|---|
| ![Gearbox Swap with a seven-speed dual-clutch gearbox chosen](art/screenshots/gearbox_swap.jpg) | ![Parts & Boost with the Custom Turbo Manifold](art/screenshots/parts_boost.jpg) |
| ![Quick Tune with a warning about too much torque](art/screenshots/quick_tune.jpg) | ![Launch & Boost while launch control holds the revs](art/screenshots/launch_boost.jpg) |
| ![Dyno: the curves of the V10 with two turbos, and those of the stock car behind them](art/screenshots/dyno.jpg) | ![Drivetrain with a ratio slider for each gear](art/screenshots/gear_ratios.jpg) |
| ![Suspension & Brakes](art/screenshots/suspension.jpg) | ![Live Data while driving](art/screenshots/live_data.jpg) |
| ![Three gauges pinned to the screen](art/screenshots/pinned_gauges.jpg) | ![Presets with a shared build code](art/screenshots/presets.jpg) |

## Install

Pick **one** of the three ways. Two copies of the mod at the same time get in each other's way.

| Way | Version you get | How |
|---|---|---|
| **BeamNG mod repository** | 1.2.0 once the BeamNG team has checked it, 1.1.0 until then | Press Subscribe on the [SimpleTune page](https://www.beamng.com/resources/simpletune.40837/), or find the mod in the game's own mod list. |
| **GitHub release** | 1.2.0 | Download `simple_tune.zip` from the [latest release](https://github.com/Johkuuu/SimpleTune/releases/latest) and put it, still zipped, into the `mods` folder of your BeamNG user folder. |
| **Source code** | 1.2.0, or newer while a new version is being made | Clone this repository, or download it with Code → Download ZIP and unzip it. Rename the folder to `simple_tune` and put it into `mods/unpacked/`, so that you get `mods/unpacked/simple_tune/lua/...`. |

**Which one is safest?** The BeamNG team checks every version before it appears in the mod
repository. New versions usually come to GitHub first, and at that point neither the BeamNG team nor
any other outside person has checked them. The mod never contains anything harmful, but the safest
way is to wait for the version the BeamNG team has checked.

**Where is the user folder?** Usually `%LOCALAPPDATA%\BeamNG\BeamNG.drive\current`.

**Open it.** Start the game, load a map with a car and press **F4**. F4, Esc or the X in the corner
closes the window. Both keys can be changed in the game's controls (search for "SimpleTune").

**Remove it.** Unsubscribe, or delete the zip or the folder. The mod keeps three files of its own in
the user folder, which you can delete as well:

- `settings/simpleTune/setups.json`: your saved builds. If it can't be read, a copy is kept next to
  it before it is written again.
- `settings/simpleTune/settings.json`: the units you picked, your pinned gauges and the "Mods" switch.
- `temp/simpleTune/partsIndex.json`: the result of the scan.

## What is simplified or made up

Some effects are not taken from the game or from measurements. They are estimates that Claude chose,
and they are listed here so that nobody mistakes them for data.

### Straight Pipe

- **Power.** The pipe gives back up to 60 % of the torque that the fitted exhaust costs in the game,
  and at most about 10 % of the engine's torque. An engine without boost loses up to 2 % at very low
  revs. The result is usually a few percent, more with a turbo. These numbers come from general
  knowledge, not from sources that were looked up.
- **Turbo.** It gets up to 12 % more drive, so boost comes earlier. The highest boost stays the same.
  The whistle is about three times as loud, so that you hear it over the exhaust. That is a choice,
  not physics.
- **Sound.** No recording is replaced: the pipe ends are opened and the game's exhaust equalizer is
  changed. The pipe is up to 6.4 dB louder than the game's own sound for the engine, which is more than
  the game allows itself.
- **Looks.** The pipe changes the sound and the power, not the looks of the car.
- **What the sound is based on.** How loudness and rasp rise with the revs comes from published
  measurements of a 1.5 l four cylinder
  ([Moustafa 1989](https://journals.ekb.eg/article_25871_00df6c1bb8333f1ae745727c083791c3.pdf)). The
  gas temperatures that decide where the pipe booms are measured too
  ([van der Walt 2002](https://eprints.soton.ac.uk/465030/1/905545.pdf)). Both papers are about
  single engines. Their numbers were read from scanned pages and are used for every engine, scaled to
  its rev limit and to a bit under half their strength.
- **What is chosen, not measured:** how much quieter and duller the pipe gets without load, the pops
  when you lift off, the extra bass, the size of the boom, how little rasp a diesel gets and how much
  a turbo takes away.

### Custom Turbo Manifold and Belt Supercharger Kit

- **Neither exists in the game.** The data of the turbo or supercharger is copied from its own car
  and linked to your engine in memory when the car is built. It adds no looks, no weight and no
  crash damage of its own.
- **Turbo size.** The game's turbos follow engine speed, not gas flow. So the turbo's data is
  stretched to your engine's rev range (0.4 to 2.5 times), and the size of the engine plays no part.
  A supercharger keeps its pulley ratio.
- **Turbos without a boost value.** Some turbos get their boost from their own car's computer. They
  are given half of what their compressor can do.
- **Too much power is possible.** With both kits fitted the game multiplies the two effects. The
  result can be far beyond what the engine is built for. The cooling of the car's radiator is raised to
  suit that power, by a simple rule and without an upper limit. An engine without a radiator gets none.

### Engine swaps

- **Only the engine's data changes**, in memory, when the car is built. The car keeps the looks of its
  original engine.
- **Weight.** The weights are the game's own, for the engine block and what is part of it. Turbo,
  intake, exhaust and gearbox keep the weight of the car's own parts. A heavier engine gets stronger
  mounts, or it would tear itself out. Engines of traffic cars and the one of the WL-40 wheel loader
  don't say what they weigh, and the car's weight then stays as it is.
- **Simple rules** adapt the cooling, the strength of the clutch, the size of the torque converter, the
  revs at which the gearbox shifts and the kind of fuel. Claude chose these rules, they are not data of
  real parts. The gear ratios stay the car's own.
- **Engines of mods with code of their own.** A turbo, supercharger or cooling that a mod's engine runs
  with its own code is run by the game's code in a car that doesn't have that code. If the game's code
  can't do that, the engine comes without its turbo or supercharger, and only the console says so.
- **Fuel.** The game knows how much energy is in gasoline, diesel and kerosene. For a mod engine that
  runs on methanol or ethanol, SimpleTune fills in textbook figures. Any other fuel is treated like
  gasoline.

### Gearbox swaps and gear ratios

- **What is real.** The game's own simulation of the new gearbox runs from the swap on. The weight and
  the looks stay, and a gear lever of the wrong kind stands still.
- **Clutch or torque converter.** The car keeps its own one if the new gearbox takes the same kind. If
  not, one comes along and is matched to the engine with simple rules.
- **Shift points.** The way it shifts comes with the new gearbox. The revs at which it shifts are moved to
  suit your engine, also with simple rules.
- **Shift code of mods.** A gearbox of a mod that decides with its own code when to shift does so with
  the game's code in a car that doesn't have that code.
- **Ratios.** The gearbox really gets the new ratios, even while you drive. In real life many gearboxes
  can't be changed like this. The speed shown is the one at the rev limit, not one the engine is sure to
  reach. Where a step between two gears gets bigger, an automatic shifts up later, so that it doesn't
  shift back down at once.

### Launch & Boost and Dyno

- **Launch control** uses the second rev limiter that the game's engines have for the two-step of drag
  cars. It works with the brake, the handbrake or the clutch pedal. It does not control wheelspin and
  does not know the best revs. An automatic with a torque converter holds the revs only as far as its
  converter lets the engine rev.
- **Boost per gear** uses the game's own table of boost for each gear. Peak output and the Dyno page
  always show full boost.
- **Dyno.** The curves are calculated from the game's engine data at full throttle and full boost,
  before losses in the gearbox and axles. Nitrous and turbo lag are not included.

### Handling

- **Suspension sliders** scale the car's springs, dampers and sway bars. The ride height is
  approximate.
- **Suspension presets** (including Drift) come from general setup practice. They were checked for
  applying correctly, not for lap times.
- **Body weight and balance.** Only part of the car's weight can be removed or moved before the
  game's physics become unstable, so the range depends on the car. The limit is a simple rule found by
  testing, not a calculation of what the game can take: no part of the body loses more than half of its
  weight, or gets lighter for its springs than is usual in that car.
- **Downforce and air resistance** are plain forces on the body, not real aerodynamics. How much air
  the car itself pushes is estimated from its size, and downforce adds some air resistance.

## Known limits

### Tested on one game version

SimpleTune uses internal game functions and data that can change in any update. In a few places it
reads the game's internal variables through Lua's debug library, which is fragile. These numbers are
for BeamNG.drive **0.41**, the only version it was tested on:

- **Combustion engines** in the game: 155. 23 of them belong to traffic cars.
- **Gearboxes** in the game: 202. 20 of them belong to traffic cars. Five more, in trucks and the ATV,
  are not in the list, because they have a splitter or a high and low range behind them.
- **Turbos and superchargers** in the game: 248. Every one was checked for being readable, but only a
  part of them was fitted and driven.
- **First scan** of the vehicle files: about 10 to 40 seconds.
- **Warnings in the game's log** that the mod's code is slow to load: about 0.2 s when your car is
  spawned or rebuilt and up to 0.3 s for some parts after a Lua reload. This is expected.

### Limits

- **Tested vehicles.** An automated test used every page and slider in every vehicle of the game, and
  swapped the engine, the gearbox and both kits in each one that has them. It drove each car for a few
  seconds, in the game's default version of it, with one engine, one gearbox and one turbo and
  supercharger picked at random. So most of the possible swaps have still never been driven. One trailer,
  the frameless dump trailer, was left out: the game stops it with an error of its own. For longer than
  that, most features were driven on a handful of vehicles, mainly the ETK 800, D-Series, SBR4, Covet,
  Piccolina and the electric SBR and Vivace variants.
- **Not every swap drives well.** A very small engine hardly moves a truck, for example. A gearbox made for
  a very different car can gear the car far too short or too long. The gearing and gear sliders and the
  car's own final drives help with that.
- **Body weight.** At both ends of the sliders the physics stayed stable in every vehicle of the game,
  each in its default version. If they still become unstable, for example with a mod, the weight goes back
  to stock and a message tells you. If the car was already thrown far away by then, the game can still
  remove it.
- **Other mods.** Mods are made in many ways, so support for them is not a promise for every mod. It
  was tested with five vehicle mods from the BeamNG repository (Gavril Vertex NA2, 2020 Hirochi CCF,
  1994 ETK K-Series, 1980's Ibishu 300BX, Hirochi Prasu) and the Beam-Monsters Chassis Pack. Every
  engine in them was fitted to an ETK 800, and one of the game's engines to each of the cars. Only a
  few of these combinations were driven, briefly and in a straight line. Of the gearboxes from other mods
  only a few have been driven. The rest were only checked for being readable.
- **Engines that are not found.** An engine that does not use the game's combustion engine, or that a
  mod names differently than the game does, is not in the list. An engine that the game could not start is
  refused.
- **Mods must stay active.** A car with an engine, a gearbox or a kit from a mod needs that mod. Without it the
  car gets its own part back, and a saved build says which mod is missing. A build code holds the
  names of the parts, not the parts themselves, so a build made with another mod needs that mod.
- **Electric cars.** Combustion engines can't go into electric cars or the other way round. Electric cars
  keep their own gearing and have no launch control or boost per gear.
- **Boost per gear** needs a turbo and a gearbox with fixed gears. A CVT has none, so it gets no gear
  sliders and no boost per gear.
- **Saved builds and build codes** leave out what SimpleTune doesn't change: paint, body panels, the
  frame, the dashboard and values set in the game's own tuning menu, except the wheel alignment.
- **Builds on another car model.** Only the engine with its parts, kits and tune and a swapped gearbox go
  along, without the radiator and nitrous. Launch control and boost per gear are part of the tune. The
  sliders of the Drivetrain page are not, so a swapped gearbox comes with its own ratios. Between two
  electric models only the tune goes along.
- **Not tested:** multiplayer (BeamMP), career mode, long drives, crash damage with tuned parts,
  towing trailers, heavy trucks with changed grip, and how most changes feel on a wheel or controller.
- **Mods that change the same things** were not tested either, except
  [Snow Anywhere!](https://www.beamng.com/resources/snow-anywhere.40297/): its snow and the grip sliders
  work together.
- **Systems other than Windows.** The mod has never been run on one. As far as known, nothing in it
  needs Windows.

## What comes next

The `main` branch is ahead of 1.2.0. So far the next version has a new sound for the Straight Pipe: recordings
of real engines with open pipes where the game has them, a tone matched to them for the other engines, and
a crackle when you lift off. [docs/DEVELOPMENT.md](docs/DEVELOPMENT.md) describes it and says what is planned.

## Code layout

This describes the `main` branch: about 17,200 lines of Lua in small files, one job each.

- `lua/ge/extensions/simpleTune.lua` and `simpleTune/`: the game-side code. Scanning and caching
  parts (`index/`), engine and gearbox swaps (`swap/`), part lists (`parts/`), build codes (`share/`),
  the modules behind the pages, and the window (`ui/`, Dear ImGui). A file named `*Tab.lua` in `ui/`
  becomes a page automatically.
- `lua/vehicle/`: the code that runs inside the car you drive and changes the engine, drivetrain,
  suspension, tires, weight, aero and exhaust.
- `lua/ge/extensions/core/input/actions/` and `settings/inputmaps/`: the F4 and Esc keys.
- `scripts/simple_tune/modScript.lua`: loads the mod when the game starts.
- `tools/`: developer tools and tests, not part of the mod. `tools/pack.ps1` builds `simple_tune.zip`
  from the last commit, with only `lua/`, `scripts/` and `settings/` in it.

## License and credits

MIT, see [LICENSE](LICENSE). It covers this repository only.

BeamNG.drive is a product of BeamNG GmbH. This mod is not made, endorsed or supported by BeamNG GmbH
or by Anthropic. It contains no game files.

Bug reports are welcome in the [issues](https://github.com/Johkuuu/SimpleTune/issues). Please say
which version you use. Fixes will most likely also be written with an AI model.
