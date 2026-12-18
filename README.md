<p align="center"><img src="art/simpletune_logo_dark.png" alt="SimpleTune" width="520"></p>

# SimpleTune

A BeamNG.drive mod for engine swaps and simple tuning, in one in-game window (F4).

**Version 1.1.0 · built and tested on BeamNG.drive 0.41.0.0 · Windows**

## Read this first: how this mod was made

SimpleTune is **vibe coded**. Every line of code, every comment and every text in
this repository, including this README, was written by an AI model:
**Claude Fable 5.2** (`claude-fable-5-2`) by Anthropic, working in Claude Code.

- The human author ([@Johkuuu](https://github.com/Johkuuu)) directed the work in plain
  language: what to build, what to change, what felt wrong. The author did not write
  the code and has not reviewed it line by line.
- No human has done a code review. There are no automated tests.
- Testing was done in two ways. The same AI model tested inside the running game:
  clicking through the window, reading values back from the game and reading the
  game's log. That covers whether a feature does what it was built to do. The author
  tested the features all along by playing: driving with them and telling the model
  what felt wrong. That play testing was informal, not a test plan.
- It was built over two days (17 and 18 December 2026) and tested on one PC, one
  game version, with no other mods installed.

Treat it as an experiment that works on the author's machine. It may break with a
game update. Use it at your own risk and expect bugs.

## What it does

All of it works on the game's own vehicles and parts. The mod ships no models, sounds
or vehicle files. It reads the game's vehicle files to find engines and parts.

The menu has six categories. Engine holds the pages Engine Swap, Parts & Boost and
Quick Tune. Handling holds Tires & Grip, Suspension & Brakes, Steering and Weight &
Aero. Drivetrain, Live Data, Presets and Settings are one page each.

| Page | What you can do |
|---|---|
| Engine Swap | Put any of the game's combustion engines into any car with a combustion engine. The game's vehicles are scanned once and cached (155 engines on 0.41). |
| Parts & Boost | Fit the engine parts the game offers for that engine (turbo, supercharger, intake, ECU, internals, exhaust, radiator, oil pan, nitrous). Adds a Straight Pipe exhaust option, a Custom Turbo Manifold that takes any turbo in the game and a Belt Supercharger Kit that takes any supercharger. Both kits fit any combustion engine and can be used together (compound charging). |
| Drivetrain | Fit the car's own gearboxes, differentials and final drives. A swap gearbox, the ZF 8HP70 8-speed automatic, can replace the car's gearbox on combustion cars. A gearing slider, and on cars with two motors a front/rear power split. On electric cars also the motors. A differential that gets no drive (for example the front one behind a rear-wheel-drive transfer case) is removed and hidden, and fitted again to match the other one when it gets drive back. |
| Tires & Grip | Tire type, wheels and tires, plus grip and pressure sliders. |
| Suspension & Brakes | Stiffness, damping, sway bar and ride height per axle, brake force, brake balance, handbrake, presets (Comfort, Sport, Track, Drift, Off-road), and the car's own suspension and brake parts. |
| Steering | The game's own wheel alignment settings (toe, camber, caster and so on) within the game's limits, and the car's own steering parts. |
| Weight & Aero | Body weight, weight balance, downforce, air resistance, and the car's own body parts that matter for them. |
| Quick Tune | Power, rev limit, limiter drop, boost and an Indestructible engine option. Electric cars get their own set (power, motor braking). |
| Live Data | Round gauges with what the engine does right now: revs, power, torque, boost, throttle, engine load, coolant, oil and exhaust temperature, and fuel. Electric cars show revs, power, torque, throttle and battery. The values are the game's own simulation; power is torque times revs at the engine, not at the wheels. The game does not simulate the air-fuel ratio, so there is no gauge for it. Click a gauge to pin it to the screen: it stays while driving, also with the window closed, and can be moved and resized. |
| Presets | Save and load complete builds: engine, parts and all settings. |
| Settings | Units for pressure (psi, bar, kPa, inHg), power (hp, bhp, kW), torque (Nm, lb-ft), weight (kg, lb), temperature (°C, °F, K) and length and speed (metric, imperial). Each one follows the game's own unit options, marked "Game" under the unit, unless you pick another. Saved in `settings/simpleTune/settings.json`. |

Every setting has a small info icon that explains it. The window has a flat, dark grey look with one orange accent color.

Sliders work while driving. Changing a part or an alignment value rebuilds the car on
the spot, which also repairs it.

## Install

1. Download this repository (Code → Download ZIP) or clone it.
2. Put the folder into your BeamNG user folder under `mods/unpacked/`, so that you get
   `mods/unpacked/simple_tune/lua/...`. The user folder is usually
   `%LOCALAPPDATA%\BeamNG\BeamNG.drive\current`.
3. Start the game, load a map, press **F4**.

The key can be changed in the game's controls (search for "SimpleTune").

To remove it, delete the folder. The mod writes three files of its own outside it:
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
  is changed. Loudness was measured by recording the PC's audio output. Nobody tuned
  it by ear.
- **Straight Pipe and turbo.** 12 % more turbine drive and a 35 % louder whistle.
  Both numbers are estimates.
- **Custom Turbo Manifold and Belt Supercharger Kit.** Neither exists in the game.
  The turbo's or supercharger's data is copied from its own car and linked to the
  current engine in memory when the car is built. Nothing is added to the car's looks
  or weight, and the unit is not linked to any crash damage. The game's turbo follows engine
  speed, not gas flow, so its map is stretched to the engine's rev range (between 0.4
  and 2.5 times) and engine size plays no part. A supercharger keeps its pulley ratio.
  Nine turbos get their boost from their own car's computer: they are given half of
  what their compressor can do, which is the model's choice. With both kits fitted
  the game multiplies the two effects. The resulting power can be far beyond what the
  engine is built for.
- **Engine swaps.** The engine's data is replaced in memory when the car is built.
  The engine's weight and looks do not change: the car keeps its original engine
  model and mass. Cooling and gearing are adapted with simple rules.
- **ZF 8HP70 swap gearbox.** The game has no such part: the car's own gearbox data
  is replaced in memory with an 8-speed automatic and a torque converter, and SimpleTune's
  own control code shifts it. The car's looks, weight and sound do not change. Taken
  from published data: the eight ratios and reverse (4.714 to 0.667, -3.317), the 700 Nm
  rating, shift times of about 0.2 s, about 0.1 s of clutch fill, the direct multi-gear
  downshifts (for example 8 to 4 to 2), the converter's 1.8 torque multiplication and
  the lock-up speeds by pedal. Not public, so estimated by the model: the whole shift
  map (at which speed and pedal it shifts in D and S), the converter's stall speed, how
  much engine torque is taken away in a shift, the throttle blip, how long a gear is
  held after a quick lift, in corners and after braking. Full-pedal upshift points are
  worked out from the fitted engine's torque curve. Left out: the real gearbox's
  neutral-at-standstill function, its learning of the driver over time, hill detection,
  temperature programs and any torque limit: above 700 Nm the tab only shows a note.
  The feel was tuned from the game's log and from Johku's driving on one car, not
  against a real 8HP car.
- **Suspension sliders.** They scale the car's springs, dampers and sway bars. The
  height in centimetres is approximate.
- **Body weight and balance.** Only part of the car's weight can be removed or moved
  before the game's physics becomes unstable, so the range depends on the car.
- **Downforce.** It is added as plain forces on the body, not as real aerodynamics.
- **Presets on the Suspension tab** (including Drift) come from general setup
  practice. They were checked for applying correctly, not for lap times or feel.

## Known limits

- Tested on BeamNG.drive 0.41.0.0 only. The mod uses internal game functions and data
  that can change in any update. In a few places it reads the game's internal
  variables through Lua's debug library, which is fragile.
- Not tested with other mods, in multiplayer (BeamMP), in career mode or on modded
  vehicles. Only the game's own engines and engine parts are offered: the scanner
  skips files that come from mods.
- Most features were tested on a handful of vehicles each, mainly the ETK 800,
  D-Series, SBR4, Covet, Piccolina and the electric SBR and Vivace variants. The
  Steering tab was tested on seven vehicles. Every turbo and supercharger was checked
  for being readable (248 units), but only a few were fitted and run, on the ETK 800
  with its own engine and a swapped V8.
- The ZF 8HP70 swap gearbox was tuned on one car, the ETK 800 with its 4.4 V8 and
  automatic gearbox, which Johku drove on a track in the game's realistic gearbox
  mode. Fitting it to a car with a manual gearbox and to one with a dual-clutch
  gearbox (both ETK 800), the arcade gearbox mode, going back to the car's own gearbox
  and saved builds were each checked once with a short straight-line drive. No other
  car model was tried.
- Combustion engines cannot be swapped into electric cars or the other way round.
- A build saved on one car model only carries the engine, its parts and the engine
  tune to another model.
- The game logs a warning that the mod's vehicle code is slow to load (about 0.2 s
  per vehicle spawn), and the same warning for several of its game-side modules after
  a Lua reload (0.05 to 0.3 s each).
- Not covered by testing: long drives, crash damage with tuned parts, trailers, heavy
  trucks with changed grip, how most changes feel on a wheel or controller.
- Windows only as far as anyone knows. Nothing in it is knowingly Windows specific,
  but it has never been run elsewhere.

## Code layout

About 10,500 lines of Lua in small files, one job each.

- `lua/ge/extensions/simpleTune.lua` and `simpleTune/`: the game-side code. Scanning
  and caching parts (`index/`), engine swaps (`swap/`), part lists (`parts/`), one
  module per tab, and the window (`ui/`, Dear ImGui). A file named `*Tab.lua` in
  `ui/` becomes a tab automatically.
- `lua/vehicle/`: the code that runs inside each vehicle and changes the engine,
  drivetrain, suspension, tires, weight, aero and exhaust while driving.
- `lua/ge/extensions/core/input/actions/` and `settings/inputmaps/`: the F4 hotkey.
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
