# SimpleTune

BeamNG.drive mod: swap any combustion engine of the game or of other mods into any car that has one and
tune it from one ImGui window (F4). The mod is Lua only, without a build step. Its tests run inside the
game (see Testing). The repo root is the mod folder
(`mods/unpacked/simple_tune`).

## Reading rules

- Do not read `lua/ge/extensions/simpleTune/ui/infoTexts.lua` unless the task is to
  edit the info texts. It is long, pure text data.
- Do not read `README.md` or `docs/DEVELOPMENT.md` unless the task is to edit them.
- Search first, then open only the files a task needs. Never read the whole repo.

## Layout

Two Lua worlds that share nothing but messages:

- **GE (game engine) Lua**: `lua/ge/extensions/`. One VM for the whole game.
  - `simpleTune.lua`: entry point, holds `version`.
  - `simpleTune/bridge.lua`: the only file that talks to vehicle Lua. It remembers what every
    car was sent, so that a tuned car the player is not in gets it back after a respawn. A new kind
    of settings needs a line in its `settingFunctions` (`test rebuild`).
  - `simpleTune/catalog.lua` + `index/`: scan the `/vehicles/` jbeam files of the game and
    of other mods into a parts index, cached in `/temp/simpleTune/partsIndex.json`. After a
    change to the player's mods only new or changed files are read (`index/modFiles.lua`).
  - `simpleTune/swapper.lua` + `swap/`: engine and gearbox swap, done in memory in
    `onJbeamLoadingPhase1`. No game or vehicle file is ever written. The gearbox goes last:
    `gearboxDonor.lua` builds it, `gearboxGraft.lua` puts it in, `couplingMatch.lua` and
    `shiftMatch.lua` fit it to the engine the car ends up with.
    `engineCheck.lua` refuses a donor engine the game could not start and drops broken extras.
    `vehicleCode.lua` tells whether a car has the Lua code that a part of another car asks for.
    `weightMatch.lua` gives the car's engine nodes the weight of the swapped engine. What depends
    on the engine and the kits together (clutch, radiator, anti-lag) is matched once, after both.
  - `simpleTune/parts.lua`, `drivetrain.lua`, `tires.lua`, `suspension.lua`,
    `steering.lua`, `body.lua` + their folders: part pickers. All but `parts.lua` are built on
    `parts/partGroup.lua`. `parts/slotRules.lua` holds the game's rules for which part fits which
    slot.
  - `simpleTune/tuner.lua`, `tireTuner.lua`, `chassisTuner.lua`, `bodyTuner.lua`
    (the last three via `liveTuner.lua`): slider settings, sent to the car. The gears' own
    ratios are the settings `gear1`, `gear2`... (`gearRatios.lua`), those of the Launch & Boost
    page are in `launchSettings.lua`.
  - `simpleTune/physicsGuard.lua`: puts the body weight back to stock if the game finds the physics of
    any tuned car unstable. How light a node may get is worked out in `lua/vehicle/simpleTune/nodeLoads.lua`.
  - `simpleTune/vehicleConfig.lua`: the mod's entry in a car's config (`simpleTune` key).
  - `simpleTune/builds.lua`, `setups.lua`, `setupCheck.lua`: saved builds in
    `/settings/simpleTune/setups.json`.
  - `simpleTune/share/`: a saved build as a text code and back (`buildCode.lua`). The packing
    (`textModel.lua`, `textCodec.lua`, `primer.lua`) is frozen: any change to it breaks every
    code players have already shared, unless `codeVersion` is raised.
  - `simpleTune/dyno.lua` + `dynoCurves.lua`: the two curves of the Dyno page: now, and the car
    as it came. The page is `ui/dynoPeaks.lua` above `ui/dynoChart.lua` + `ui/dynoAxes.lua`.
    Keep it this simple: no choices and no buttons.
  - `simpleTune/units.lua`: the only place that knows units. Every number with a unit goes through
    it, also in info texts: write `{length:0.02}` there, never "2 cm". A slider in a unit stores
    `units.fromSlider`. `test units` reads every page but Settings in several sets of units.
  - `simpleTune/ui/`: the window. `*Tab.lua` files are found by `ui/tabRegistry.lua`
    by file name, so nothing requires them.
- **Vehicle Lua**: `lua/vehicle/`. One VM per car, recreated on every respawn or part change.
  - `extensions/simpleTuneVlua.lua`: entry point, loaded by the bridge.
  - `simpleTune/*.lua`: one module per effect (torque curve, rev limiter, boost,
    exhaust, tires, chassis, body...). The straight pipe's sound: `exhaustSound.lua` runs it, `exhaustVoices.lua`
    holds which of the game's sounds an engine gets and its tone (numbers measured outside the game, don't guess
    new ones), `exhaustCrackle.lua` makes the pops (`test exhaustSound`). `dynoCurve.lua` picks the points of the torque curve that
    are sent with the peaks. `boost.lua` only passes on to `turboBoost.lua` and
    `superchargerBoost.lua`. Damping, sway bars and boost belong to the car's drive modes too:
    a tune is a factor or an offset on top of what the mode sets (`adaptiveSuspension.lua`).
    `settingLimits.lua` leaves out numbers no car can take: a new suspension, brake, tire, weight or aero
    setting needs an entry in its module's `limits`, or it never reaches the module.
- `lua/ge/extensions/core/input/actions/simple_tune.json` and
  `settings/inputmaps/keyboard_simple_tune.json`: the F4 and Esc actions and their default
  keys. Esc has its own action map, active only while the window is on show (`ui/closeKey.lua`).
- `scripts/simple_tune/modScript.lua`: loads the `simpleTune` extension when the
  mod is activated; the rest follow through `M.dependencies`. The game runs it again when
  mods change, so it takes an older version out of memory first (`test update`).
- `tools/pack.ps1`: builds `simple_tune.zip` (the BeamNG repository upload) from HEAD
  with `git archive`. Only `lua/`, `scripts/`, `settings/` are shipped; everything
  else in the repo (README, CLAUDE.md, LICENSE, `docs/`, `art/`, `tools/`) stays out. Never
  rename the zip: the repository replaces old versions by file name.
- `tools/game.ps1`: developer tool that drives a running game from PowerShell through
  the game's own MCP server (local only): run GE or car Lua, reload, read the log, take
  screenshots. Not shipped. Its commands are listed at the top of the file.
- `tools/testKit.lua` + `tools/tests/`: tests that run inside the game (`game.ps1 test`). The
  commands a test can use are the functions of `t` in `testKit.lua`. Not shipped.
- `tools/check.sh`: checks syntax, lint, English-only characters and the version lines
  without the game (needs `luajit` and `luacheck`).
- `tools/gameWindow.ps1`: loaded by `game.ps1`. Keeps the test game minimized, shows it on the
  second monitor while a picture is taken, changes its window form, and restores the player's own
  settings on `stop`.
- `tools/gameSound.ps1`: loaded by `game.ps1`. Mutes the test game in Windows' volume mixer.

## GE / vehicle boundary

- GE to car: `bridge.lua` sends `simpleTuneVlua.<fn>(<serialize(settings)>)` with
  `queueLuaCommand`. Never build such commands by hand elsewhere.
- Car to GE: hooks `onSimpleTuneInfo`, `onSimpleTuneResult`, `onSimpleTuneLive`.
  The bridge then raises `onSimpleTuneEngineReady(vehicleId, info)`, the signal that a
  car is new or rebuilt. Most modules drop their cached views on it.
- Vehicle modules capture stock values once at init and always compute from those,
  so applying a tune twice never compounds.
- Parts and the engine swap change the car's config and rebuild it
  (`core_vehicle_partmgmt.setConfig`, which merges shallowly: pass complete tables).
  Slider tunes are applied live without a rebuild.

## Conventions

- English everywhere: code, comments, logs, UI text.
- One responsibility per file, header comment stating it, under about 200 lines.
- `local M = {}` modules, no globals. Extensions are named `simpleTune_<file>`.
- Logging: `log("I"|"W"|"E", "simpleTune", message)`. No `print`.
- `pcall` around file access, jbeam work, game internals and anything called from
  draw code: a tab whose draw function fails is left out, tried again a few times, and then stays
  out until the car is rebuilt (`ui/tabErrors.lua`).
- Data read from disk (cache, setups, car config, files of other mods) is untrusted: check types, clamp numbers.
- No per-frame allocations in `ui/`: create `ImVec2`, pointers and buffers at file
  level and reuse them. Multiply pixel sizes by `theme.scale()`.
- Bump `version` in `simpleTune.lua`, the "**Version x.y.z is ...**" line in `README.md` (`check.sh` and
  `pack.ps1` look for it) and the version in `docs/DEVELOPMENT.md` (nothing checks that one) together.
  Headings with a version in them are link targets: check the links in both files afterwards. The parts cache
  key includes the version, so a bump rescans once.
- `README.md` describes the latest release. What only the version in development has goes into
  `docs/DEVELOPMENT.md` (in the source code, being worked on, later, what is simplified, limits); the README
  only sums it up in a few lines. A pull request that adds something for players updates
  `docs/DEVELOPMENT.md`, and the few lines in the README too if it is a main feature. At a release, move that
  into the README's main text and change the version tables.
- One home for each fact in the README: how an effect is made or estimated in "What is simplified or made up",
  what it means for the player in "Known limits". Link instead of repeating. Numbers that change with a game
  update stand only in its list "Tested on one game version". In `docs/DEVELOPMENT.md` such a number names its
  game version.
- Texts about how the mod is made say "Claude", never which model.
- UI and README text must stay honest about what is simulated or made up.

## Testing

1. Without the game: `tools/check.sh`. It finds syntax errors, unknown globals and forgotten
   version lines, but runs none of the mod's code.
2. Push, then on the PC `& tools\game.ps1 start` and `deploy <branch>`: puts the pushed commit
   in the mod folder and reloads what has changed.
3. `test` runs `tools/tests/smoke.lua` in the game, `test smoke,dyno` the files named. A test also
   fails when SimpleTune logs an error or a warning, or the game disables a car after a Lua error. Add a test for a new feature, and a new
   page to the list in `smoke.lua` and in `carRobot.lua`.
4. Look at the pictures: `shot`, and the sheets that `test` and `views` put together.
5. `stop`.

`rules` checks the matching rules of the swaps on made-up cars, `failures` what happens when the mod
itself fails, `pages` the search of the swap pages and what scrolls: run it after any change to the
layout of a page or the window.

The stress tests, for after a bigger change: `allcars` uses every page, slider and swap in every
vehicle (hours; `allcars:covet` runs one car), `monkey` clicks at random, `chaos`, `badData`,
`badFiles`, `swapEdges`, `uiEdges` and `driveModes` go for the edges. What `allcars` and `monkey`
do with a car is in `tools/carRobot.lua`. `bodyLimits` takes the weight sliders of every vehicle to
their ends and watches for unstable physics (half an hour): run it after any change to node weights.
`drivetrain` switches the transfer cases of every car there and back (half an hour): run it after any
change to the part pickers of the drivetrain.

`level`, `reload`, `reloadcar`, `lua`, `vlua`, `tab` and `logs` are there for everything else.
Tests can click and drag widgets by their label (`t.click`, `t.drag`). By hand in the game,
Ctrl+L reloads GE Lua and Ctrl+R the car; the log is `<user folder>/beamng.log`.

Tests run without snow: `start` switches the mod Snow Anywhere off and `stop` puts the player's
setting back. Test a new feature once with `snow on`, to see that the two mods get along.

The test game always runs minimized, because the PC is in use while tests run. Its sound is on,
but muted in Windows' volume mixer. `start`, `level`, `shot`, `test` and `views` show it for some
seconds on the second monitor, behind the other windows. Start it only with `game.ps1 start`, never by
hand, and always end with `stop`, also after a crash, because `stop` puts the player's display,
graphics and volume settings back.
In every test round open the page that was changed and run `views`: it shows the game in
several window sizes, borderless, fullscreen and with the lowest and the highest quality preset, and takes
a `shot` of each. Look at all of them.
