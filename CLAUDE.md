# SimpleTune

BeamNG.drive mod: swap any engine of the game or of other mods into any car and tune it from one ImGui
window (F4). Lua only, no build step, no test runner. The repo root is the mod folder
(`mods/unpacked/simple_tune`).

## Reading rules

- Do not read `lua/ge/extensions/simpleTune/ui/infoTexts.lua` unless the task is to
  edit the info texts. It is long, pure text data.
- Do not read `README.md` unless the task is to edit it.
- Search first, then open only the files a task needs. Never read the whole repo.

## Layout

Two Lua worlds that share nothing but messages:

- **GE (game engine) Lua**: `lua/ge/extensions/`. One VM for the whole game.
  - `simpleTune.lua`: entry point, holds `version`.
  - `simpleTune/bridge.lua`: the only file that talks to vehicle Lua.
  - `simpleTune/catalog.lua` + `index/`: scan the `/vehicles/` jbeam files of the game and
    of other mods into a parts index, cached in `/temp/simpleTune/partsIndex.json`. After a
    change to the player's mods only new or changed files are read (`index/modFiles.lua`).
  - `simpleTune/swapper.lua` + `swap/`: engine swap, done in memory in
    `onJbeamLoadingPhase1`. No game or vehicle file is ever written.
  - `simpleTune/parts.lua`, `drivetrain.lua`, `tires.lua`, `suspension.lua`,
    `steering.lua`, `body.lua` + their folders: part pickers, built on `parts/partGroup.lua`.
  - `simpleTune/tuner.lua`, `tireTuner.lua`, `chassisTuner.lua`, `bodyTuner.lua`
    (the last three via `liveTuner.lua`): slider settings, sent to the car.
  - `simpleTune/vehicleConfig.lua`: the mod's entry in a car's config (`simpleTune` key).
  - `simpleTune/builds.lua`, `setups.lua`, `setupCheck.lua`: saved builds in
    `/settings/simpleTune/setups.json`.
  - `simpleTune/share/`: a saved build as a text code and back (`buildCode.lua`). The packing
    (`textModel.lua`, `textCodec.lua`, `primer.lua`) is frozen: any change to it breaks every
    code players have already shared, unless `codeVersion` is raised.
  - `simpleTune/ui/`: the window. `*Tab.lua` files are found by `ui/tabRegistry.lua`
    by file name, so nothing requires them.
- **Vehicle Lua**: `lua/vehicle/`. One VM per car, recreated on every respawn or part change.
  - `extensions/simpleTuneVlua.lua`: entry point, loaded by the bridge.
  - `simpleTune/*.lua`: one module per effect (torque curve, rev limiter, boost,
    exhaust, tires, chassis, body...).
- `lua/ge/extensions/core/input/actions/simple_tune.json` and
  `settings/inputmaps/keyboard_simple_tune.json`: the F4 and Esc actions and their default
  keys. Esc has its own action map, active only while the window is on show (`ui/closeKey.lua`).
- `scripts/simple_tune/modScript.lua`: loads the `simpleTune` extension when the
  mod is activated; the rest follow through `M.dependencies`.
- `tools/pack.ps1`: builds `simple_tune.zip` (the BeamNG repository upload) from HEAD
  with `git archive`. Only `lua/`, `scripts/`, `settings/` are shipped; everything
  else in the repo (README, CLAUDE.md, LICENSE, `art/`, `tools/`) stays out. Never
  rename the zip: the repository replaces old versions by file name.
- `tools/game.ps1`: developer tool that drives a running game from PowerShell through
  the game's own MCP server (local only): run GE or car Lua, reload, read the log, take
  screenshots. Not shipped. Its commands are listed at the top of the file.
- `tools/gameWindow.ps1`: loaded by `game.ps1`. Keeps the test game muted and on the second
  monitor, changes its window form, and restores the player's own settings on `stop`.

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
  draw code: an error in a tab's draw function disables that tab.
- Data read from disk (cache, setups, car config, files of other mods) is untrusted: check types, clamp numbers.
- No per-frame allocations in `ui/`: create `ImVec2`, pointers and buffers at file
  level and reuse them. Multiply pixel sizes by `theme.scale()`.
- Bump `version` in `simpleTune.lua` and the version line in `README.md` together.
  The parts cache key includes the version, so a bump rescans once.
- UI and README text must stay honest about what is simulated or made up.

## Testing

There is no Lua interpreter outside the game. Load changes in the game: Ctrl+L
reloads GE Lua, Ctrl+R reloads the car. Then check
`<user folder>/beamng.log` for lines containing `simpleTune` with `|E|` or `|W|`.

Without the keyboard: `& tools\game.ps1 start`, then `level`, `reload`, `reloadcar`,
`lua`, `vlua`, `tab`, `shot` and `logs`. End with `stop`, which also switches the
game's MCP server off again. ImGui widgets cannot be clicked this way: call the module
functions the widgets call, and use `shot` to look at the window.

The test game always runs muted and on the second monitor: the first one is in use while
tests run. Start it only with `game.ps1 start`, never by hand, and always end with `stop`,
also after a crash, because `stop` puts the player's display, graphics and volume settings back.
In every test round open the page that was changed and run `views`: it shows the game in
several window sizes, borderless, fullscreen and with several quality presets, and takes
a `shot` of each. Look at all of them.
