<p align="center"><img src="art/simpletune_logo_dark.png" alt="SimpleTune" width="520"></p>

# SimpleTune

A BeamNG.drive mod for engine swaps and simple tuning, in one in-game window. Press **F4**, pick a
page and change the car while you drive.

| | Version | Where to get it |
|---|---|---|
| **Released** | **1.1.0** | [GitHub release](https://github.com/Johkuuu/SimpleTune/releases/latest) or the [BeamNG mod repository](https://www.beamng.com/resources/simpletune.40837/) |
| **In development** | 1.2.0, not finished | only as source code, on the `main` branch of this repository |

Made for BeamNG.drive 0.41 on Windows.

**On this page:** [How it was made](#read-this-first-how-this-mod-was-made) ·
[Released and in development](#released-and-in-development) ·
[What it does](#what-it-does) ·
[Screenshots](#screenshots) ·
[Install](#install) ·
[What is simplified or made up](#what-is-simplified-or-made-up) ·
[Known limits](#known-limits) ·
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
  to do. Since the work on 1.2.0 began there are also automated tests (`tools/tests`), which drive
  the running game through the features. One of them goes through every page, slider and kind of swap
  in every vehicle of the game.
- **Testing by the author.** The author has tested the features all along by playing: driving with
  them and telling Claude what felt wrong. That was informal, not a test plan.
- **One PC, one game version.** All testing in the game was done on the author's PC with
  BeamNG.drive 0.41.

The first version was built over two days (17 and 18 December 2026), and the work has gone on since
then.

Treat it as an experiment that works on the author's machine. It may break with a game update. Use
it at your own risk and expect bugs.

## Released and in development

### Released: 1.1.0

This is the version you get from GitHub Releases and from the BeamNG mod repository. It has
everything listed under [What it does](#what-it-does). New in 1.1.0:

- **Engines from your other mods** in Engine Swap. The Custom Turbo Manifold and the Belt
  Supercharger Kit take the turbos and superchargers of mods too.
- **Build codes.** A saved build can be shared as a short text code.
- **The window** closes with Esc and stays above the minimap and the game's other overlays.
- **The Straight Pipe** is louder and follows revs and load more closely. The turbo whistle is
  easier to hear over it.
- **Fixes**, for example for wheel alignment in saved builds, pinned gauges and oil cooling after
  an engine swap.

The full list is in the [release notes](https://github.com/Johkuuu/SimpleTune/releases/tag/v1.1.0).

### In development: 1.2.0

**Version 1.2.0 is not finished and not released.** Nothing in this section is in the released
version yet, and it can still change.

#### Already in the source code, still being tested and fixed

These are on the `main` branch.

- **Gearbox Swap**, a new page: put a gearbox of the game or of your other mods into any car that
  has a combustion engine and a gearbox. Manual, automatic, dual-clutch, sequential or CVT.
- **Launch & Boost**, a new page: launch control that holds the revs you choose until you let go of
  the brake, and turbo boost set separately for each gear.
- **Dyno**, a new page: the power and torque curves of the engine. Faint lines behind them show the
  car before you changed it.
- **A ratio slider for every gear** on the Drivetrain page, with the speed each gear reaches.
- **Weight of a swapped engine.** The car gets heavier or lighter with the engine you put in, and
  the engine list shows what each one weighs.
- **Better fitting after a swap.** The radiator is matched to the turbo and supercharger kits too, a
  small engine gets a smaller torque converter if the car's own one would hold it down, and a rally
  car's anti-lag comes out when the engine has no turbo.
- **Saved builds and build codes** also hold the swapped gearbox, the gear ratios, launch control
  and boost per gear. If the engine or gearbox of a build can't be fitted, the page says so and its
  tune is left out.
- **Units** you pick in Settings are also used in the info texts and for wheel alignment.
- **The car's own settings stay.** Changing only the brakes no longer resets the dampers and sway
  bars that the car's drive mode has set. Changing only the grip no longer resets a tire pressure you
  set from inside the car. The other way round, your damping, sway bar and boost settings stay when
  you change the drive mode.
- **Safer body weight limits** for each car, so that the sliders no longer make its physics unstable
  in any vehicle of the game. If it still happens, for example with a mod, the weight goes back to
  stock and the game shows a message.
- **Engine swaps** refuse an engine that the game could not start.
- **The window** opens on Quick Tune, and Esc closes an open list before it closes the window.
- **A big test** used every page, slider and kind of swap in every vehicle of the game. What it found
  is fixed.

#### Later, in a version that is not decided yet

- **3D models for the Straight Pipe** on the ETK 800-Series, K-Series and I-Series and the
  Autobello Piccolina. So far the pipe changes the sound and the power, not the looks.

There are separate lists of [what is simplified in 1.2.0](#only-in-120-in-development) and
[what it can't do](#only-in-120-in-development-1).

## What it does

This section describes the released version, 1.1.0.

SimpleTune works on the game's own vehicles and on vehicles from other mods, as far as those are
built like the game's. It ships no models, sounds or vehicle files. It reads the vehicle files of
the game and of your active mods to find engines and parts, and never changes them.

| Menu | Page | What you can do |
|---|---|---|
| **Engine** | Engine Swap | Put any combustion engine of the game or of your other mods into any car with a combustion engine. BeamNG.drive 0.41 has 155 such engines. 23 of them are simplified engines of traffic cars, listed only when you switch on "Traffic". Engines from mods are marked "(mod)". Switch off "Mods" to hide them. |
| | Parts & Boost | Fit the parts the game has for that engine: turbo, supercharger, intake, ECU, internals, exhaust, radiator, oil pan and nitrous. On top of those, SimpleTune adds a Straight Pipe exhaust, a Custom Turbo Manifold that takes any turbo and a Belt Supercharger Kit that takes any supercharger, from the game or from your mods. Both kits fit any combustion engine and can be used together. |
| | Quick Tune | Power, rev limit, limiter drop, boost and an Indestructible engine option. Electric cars have power, motor braking and an Indestructible motors option. |
| **Drivetrain** | Drivetrain | Fit the car's own gearboxes, transfer cases, differentials, final drives, clutches and torque converters, on electric cars also the motors. A slider makes the whole gearing shorter or longer. Cars with an adjustable center differential or a motor on each axle also have a front/rear power split. A differential that gets no drive is taken out. When it gets drive back, one that matches the other axle is fitted. |
| **Handling** | Tires & Grip | Tire type, wheels and tires, plus grip and pressure sliders. |
| | Suspension & Brakes | Stiffness, damping, sway bar and ride height per axle, brake force, brake balance and handbrake. Presets (Comfort, Sport, Track, Drift, Off-road), and the car's own suspension and brake parts. |
| | Steering | The game's own wheel alignment settings (toe, camber, caster and so on) within the game's limits, and the car's own steering parts. |
| | Weight & Aero | Body weight, weight balance, downforce and air resistance, and the car's own body parts that matter for them. |
| **Live Data** | Live Data | Round gauges for revs, power, torque, boost, throttle, engine load, coolant, oil and exhaust temperature, and fuel. Electric cars show revs, power, torque, throttle and battery. Click a gauge to pin it to the screen: it stays there while you drive with the window closed, and can be moved and resized. |
| **Presets** | Presets | Save and load builds: engine, parts and all SimpleTune settings. "Share" turns a saved build into a short text code (about 500 to 1000 characters) for a chat or a forum, and "Paste build code" adds a build somebody else has shared. |
| **Settings** | Settings | Units for pressure (psi, bar, kPa, inHg), power (hp, bhp, kW), torque (Nm, lb-ft), weight (kg, lb), temperature (°C, °F, K), and length and speed (metric, imperial). Each one follows the game's own unit option unless you pick another. |

Good to know:

- **Info icons** explain every setting.
- **You only see what the car has.** An axle without a sway bar has no sway bar slider, for example,
  and one with leaf springs has no height slider.
- **Sliders** work while driving. Changing a part or an alignment value rebuilds the car on the
  spot, which also repairs it.
- **Save a build to keep your work.** Slider settings that are not in a saved build are gone when you
  pick another car or close the game.
- **The first time** you open Engine Swap, all vehicle files are scanned, which takes about 10 to 40
  seconds. The result is kept until the game or SimpleTune is updated. After a change to your mods
  only the changed files are read again.
- **The gauges** show the game's own simulation. Power is torque times revs at the engine, not at
  the wheels. The game does not simulate the air-fuel ratio, so there is no gauge for it.

## Screenshots

All pictures show the released version, 1.1.0.

![Engine Swap: the engine list with a V10 chosen for an ETK 800](art/screenshots/engine_swap.jpg)

| | |
|---|---|
| ![Parts & Boost with the Custom Turbo Manifold](art/screenshots/parts_boost.jpg) | ![Quick Tune with a warning about too much torque](art/screenshots/quick_tune.jpg) |
| ![Suspension & Brakes](art/screenshots/suspension.jpg) | ![Live Data while driving](art/screenshots/live_data.jpg) |
| ![Three gauges pinned to the screen](art/screenshots/pinned_gauges.jpg) | ![Presets with a shared build code](art/screenshots/presets.jpg) |

The snow in the pictures is not part of SimpleTune. It comes from the mod
[Snow Anywhere!](https://www.beamng.com/resources/snow-anywhere.40297/) by duckstz.

## Install

Pick **one** of the three ways. Two copies of the mod at the same time get in each other's way.

| Way | Version you get | How |
|---|---|---|
| **BeamNG mod repository** | 1.1.0 | Press Subscribe on the [SimpleTune page](https://www.beamng.com/resources/simpletune.40837/), or find the mod in the game's own mod list. |
| **GitHub release** | 1.1.0 | Download `simple_tune.zip` from the [latest release](https://github.com/Johkuuu/SimpleTune/releases/latest) and put it, still zipped, into the `mods` folder of your BeamNG user folder. |
| **Source code** | 1.2.0, unfinished | Clone this repository, or download it with Code → Download ZIP and unzip it. Rename the folder to `simple_tune` and put it into `mods/unpacked/`, so that you get `mods/unpacked/simple_tune/lua/...`. |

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
  changed. The pipe is up to 6.4 dB louder than the engine's own recording, which is more than the
  game allows itself.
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
  result can be far beyond what the engine is built for. In 1.1.0 the kits don't bring a bigger
  radiator.

### Engine swaps

- **Only the engine's data changes**, in memory, when the car is built. In 1.1.0 the car keeps the
  looks and the weight of its original engine.
- **Simple rules** adapt the cooling, the strength of the clutch, the revs at which the gearbox
  shifts and the kind of fuel. The gear ratios stay the car's own.
- **Fuel.** The game knows how much energy is in gasoline, diesel and kerosene. For a mod engine that
  runs on methanol or ethanol, SimpleTune fills in textbook figures. Any other fuel is treated like
  gasoline.

### Handling

- **Suspension sliders** scale the car's springs, dampers and sway bars. The ride height is
  approximate.
- **Suspension presets** (including Drift) come from general setup practice. They were checked for
  applying correctly, not for lap times.
- **Body weight and balance.** Only part of the car's weight can be removed or moved before the
  game's physics become unstable, so the range depends on the car. At the lightest setting a few
  vehicles, such as the Bruckell Lansdale, can still become unstable, and the game then removes them.
  Version 1.2.0 will fix that.
- **Downforce and air resistance** are plain forces on the body, not real aerodynamics. How much air
  the car itself pushes is estimated from its size, and downforce adds some air resistance.

### Only in 1.2.0 (in development)

- **Weight of a swapped engine.** The weights are the game's own, for the engine block and what is
  part of it. Turbo, intake, exhaust and gearbox keep the weight of the car's own parts, and the car
  keeps the looks of its own engine. A heavier engine gets stronger mounts, or it would tear itself
  out. Engines of traffic cars and the one of the WL-40 wheel loader don't say what they weigh, and
  the car's weight then stays as it is.
- **Body weight limits.** The limit is a simple rule found by testing, not a calculation of what the
  game can take: no part of the body loses more than half of its weight, or gets lighter for its
  springs than is usual in that car. The range is smaller than in 1.1.0 in many cars.
- **Gearbox swaps.** The game's own simulation of the new gearbox runs from then on, but the weight
  and the looks stay, and a gear lever of the wrong kind stands still. The car keeps its own clutch
  or torque converter if the new gearbox takes the same kind. If not, one comes along and is matched
  to the engine with simple rules.
- **Gear ratios.** The gearbox really gets the new ratios, even while you drive. In real life many
  gearboxes can't be changed like this. The speed shown is the one at the rev limit, not one the
  engine is sure to reach. Where a step between two gears gets bigger, an automatic shifts up later,
  so that it doesn't shift back down at once.
- **Launch control** uses the second rev limiter that the game's engines have for the two-step of
  drag cars. It works with the brake, the handbrake or the clutch pedal. It does not control
  wheelspin and does not know the best revs. An automatic with a torque converter holds the revs
  only as far as its converter lets the engine rev.
- **Boost per gear** uses the game's own table of boost for each gear. It needs a turbo and a gearbox
  with fixed gears. Peak output and the Dyno page always show full boost.
- **Dyno.** The curves are calculated from the game's engine data at full throttle and full boost,
  before losses in the gearbox and axles. Nitrous and turbo lag are not included.

## Known limits

### In both versions

- **Game version.** Tested on BeamNG.drive 0.41 only. The mod uses internal game functions and data
  that can change in any update. In a few places it reads the game's internal variables through Lua's
  debug library, which is fragile.
- **Tested vehicles.** Most features were driven on a handful of vehicles, mainly the ETK 800,
  D-Series, SBR4, Covet, Piccolina and the electric SBR and Vivace variants. Every turbo and
  supercharger of the game was checked for being readable (248 units), but only a few were fitted and
  driven.
- **Not every swap drives well.** A very small engine can't move a truck, for example.
- **Other mods.** Mods are made in many ways, so support for them is not a promise for every mod. It
  was tested with five vehicle mods from the BeamNG repository (Gavril Vertex NA2, 2020 Hirochi CCF,
  1994 ETK K-Series, 1980's Ibishu 300BX, Hirochi Prasu) and the Beam-Monsters Chassis Pack. Every
  engine in them was fitted to an ETK 800, and one of the game's engines to each of the cars. Only a
  few of these combinations were driven, briefly and in a straight line.
- **Engines that are not found.** An engine that does not use the game's combustion engine, or that a
  mod names differently than the game does, is not in the list.
- **Mods must stay active.** A car with an engine or a kit from a mod needs that mod. Without it the
  car gets its own part back, and a saved build says which mod is missing.
- **Electric cars.** Combustion engines can't go into electric cars or the other way round.
- **Saved builds and build codes** leave out what SimpleTune doesn't change: paint, body panels, the
  frame, the dashboard and values set in the game's own tuning menu, except the wheel alignment. A
  code holds the names of the parts, not the parts themselves, so a build made with another mod needs
  that mod.
- **Builds on another car model.** Only the engine, its parts and kits and the engine tune go along,
  without the radiator and nitrous. Between two electric models only the tune goes along.
- **Not tested:** multiplayer (BeamMP), career mode, long drives, crash damage with tuned parts,
  towing trailers, heavy trucks with changed grip, and how most changes feel on a wheel or controller.
- **Mods that change the same things** were not tested either, except Snow Anywhere!: its snow and
  the grip sliders work together.
- **Log warnings.** The game logs that the mod's code is slow to load, about 0.2 s when your car is
  spawned or rebuilt and up to 0.3 s for some parts after a Lua reload. This is expected.
- **Systems other than Windows.** The mod has never been run on one. As far as known, nothing in it
  needs Windows.

### Known bugs in 1.1.0 (the fixes will come with 1.2.0)

- An engine without a turbo in one of the game's rally cars with anti-lag makes the game disable the
  car when you lift off the throttle.
- A heavy vehicle with an automatic gearbox hardly moves with a small engine, because its torque
  converter is too big for that engine.
- Any change on Suspension & Brakes puts adaptive dampers and sway bars back to stock until you change
  the drive mode again.
- Two engines are missing from the list, because they share their name and power with another one: a
  1.5L DOHC of the Covet and a 2.0L DOHC of the Pessima.

### Only in 1.2.0 (in development)

- Gearboxes with a splitter or a high and low range behind them (five in the game, in trucks and the
  ATV) are not in the list.
- Electric cars keep their own gearing and have no launch control or boost per gear.
- A gearbox made for a very different car can gear the car far too short or too long. The gearing
  and gear sliders and the car's own final drives help with that.
- A CVT has no fixed gears, so it gets no gear sliders and no boost per gear.
- Gearboxes from other mods were only checked for being readable, not driven. A car with one needs that
  mod to stay active.
- A build loaded on another car model also brings its swapped gearbox, launch control and boost per
  gear.
- A build code made with 1.2.0 loses its gearbox and its gear and launch settings in 1.1.0.

## Code layout

This describes the `main` branch: about 16,000 lines of Lua in small files, one job each.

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

MIT, see [LICENSE](LICENSE). The license was picked as a common default for open source. It covers
this repository only.

BeamNG.drive is a product of BeamNG GmbH. This mod is not made, endorsed or supported by BeamNG GmbH
or by Anthropic. It contains no game files.

Bug reports are welcome in the [issues](https://github.com/Johkuuu/SimpleTune/issues). Please say
which version you use. Fixes will most likely also be written with an AI model.
