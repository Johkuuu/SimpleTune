# SimpleTune 1.2.0: in development

**Version 1.2.0 is not finished and not released.** Nothing on this page is in the released version
yet, and it can still change. What the released version does is in the [README](../README.md).

**On this page:** [Already in the source code](#already-in-the-source-code-still-being-tested-and-fixed) ·
[Being worked on now](#being-worked-on-now) ·
[Later](#later-in-versions-that-are-not-decided-yet) ·
[What is simplified or made up](#what-is-simplified-or-made-up-in-120) ·
[Known limits](#known-limits-of-120)

## Already in the source code, still being tested and fixed

These are on the `main` branch.

- **Gearbox Swap**, a new page: put a gearbox of the game or of your other mods into any car that
  has a combustion engine and a gearbox. Manual, automatic, dual-clutch, sequential or CVT.
- **Launch & Boost**, a new page: launch control that holds the revs you choose until you let go of
  the brake, and turbo boost set separately for each gear.
- **Dyno**, a new page: the power and torque curves of the engine. Faint lines behind them show the
  car before you changed it.
- **A ratio slider for every forward gear** on the Drivetrain page, with the speed each gear reaches.
- **Weight of a swapped engine.** The car gets heavier or lighter with the engine you put in, and
  the engine list shows what each one weighs.
- **Better fitting after a swap.** The radiator is matched to the turbo and supercharger kits too, a
  small engine gets a smaller torque converter if the car's own one would hold it down, and a rally
  car's anti-lag comes out when the engine has no turbo.
- **Another transfer case** takes the differentials along: one that gets no drive is taken out, and an
  axle that gets drive also gets a differential that matches the other axle.
- **Saved builds and build codes** also hold the swapped gearbox, the gear ratios, launch control
  and boost per gear. If the engine or gearbox of a build can't be fitted, the page says so and its
  tune is left out.
- **Units** you pick in Settings are also used in the info texts and for wheel alignment.
- **The car's own settings stay.** Changing only the brakes no longer resets the dampers and sway
  bars that the car's drive mode has set. Changing only the grip no longer resets a tire pressure you
  set from inside the car. The other way round, your damping, sway bar and boost settings stay when
  you change the drive mode.
- **Safer body weight limits** for each car. At both ends of the sliders the physics now stay stable
  in every vehicle of the game (0.41). If they still become unstable, for example with a mod, the
  weight goes back to stock and a message tells you. If the car was already thrown far away by then,
  the game can still remove it.
- **Engine swaps** refuse an engine that the game could not start.
- **Electric cars with different motors** can show a little less power than in 1.1.0. The car has not
  changed: the peak of all motors together is shown now, not the sum of each motor's own peak.
- **The window** opens on Quick Tune, and Esc closes an open list before it closes the window. Every
  page keeps its own scroll position.
- **The lists of engines and gearboxes** scroll by themselves, so the buttons above them stay in view.
  The search takes several words in any order, such as "etk i6", also a fuel or a gearbox type such as
  "dct", and says why it finds nothing.
- **Replacing the mod while the game runs.** If you switch an older SimpleTune off in the mod manager and
  put 1.2.0 in its place, the window is the new one at once. A car that is already on the map keeps the
  old code until you reload it (Ctrl+R), and a message says so. Restarting the game after an update is
  still the safe way: a zip that is overwritten while the game uses it can't be read until then.
- **A big test** used every page and slider in every vehicle of the game (0.41), and swapped the
  engine, the gearbox and both kits in each one that has them. What it found is fixed.

## Being worked on now

Nothing at the moment.

## Later, in versions that are not decided yet

- **3D models for the Straight Pipe.** So far the pipe does
  [not change the looks](../README.md#straight-pipe). The plan is to give every car its own model
  over time. The first ones are for the ETK 800-Series, K-Series and I-Series and the Autobello
  Piccolina.

## What is simplified or made up in 1.2.0

The README lists [what is simplified](../README.md#what-is-simplified-or-made-up) in the released
version. The same applies to 1.2.0, except that the radiator is matched to the two kits and a
swapped engine changes the car's weight. New in 1.2.0:

- **Weight of a swapped engine.** The weights are the game's own, for the engine block and what is
  part of it. Turbo, intake, exhaust and gearbox keep the weight of the car's own parts. A heavier
  engine gets stronger mounts, or it would tear itself out. Engines of traffic cars and the one of
  the WL-40 wheel loader don't say what they weigh, and the car's weight then stays as it is.
- **Body weight limits.** The limit is a simple rule found by testing, not a calculation of what the
  game can take: no part of the body loses more than half of its weight, or gets lighter for its
  springs than is usual in that car. In many cars the range is smaller than in 1.1.0.
- **Torque converter after an engine swap.** How much smaller it gets for a small engine comes from a
  simple rule that Claude chose, not from a real part.
- **Gearbox swaps.** The game's own simulation of the new gearbox runs from then on, but the weight
  and the looks stay, and a gear lever of the wrong kind stands still. The car keeps its own clutch
  or torque converter if the new gearbox takes the same kind. If not, one comes along and is matched
  to the engine with simple rules. A gearbox of a mod that decides with its own code when to shift
  does so with the game's code in a car that doesn't have it. The same goes for a turbo, supercharger
  or cooling that a mod's engine runs with its own code. If the game's code can't run such a turbo or
  supercharger, the engine comes without it, and only the console says so.
- **Gear ratios.** The gearbox really gets the new ratios, even while you drive. In real life many
  gearboxes can't be changed like this. The speed shown is the one at the rev limit, not one the
  engine is sure to reach. Where a step between two gears gets bigger, an automatic shifts up later,
  so that it doesn't shift back down at once.
- **Launch control** uses the second rev limiter that the game's engines have for the two-step of
  drag cars. It works with the brake, the handbrake or the clutch pedal. It does not control
  wheelspin and does not know the best revs. An automatic with a torque converter holds the revs
  only as far as its converter lets the engine rev.
- **Boost per gear** uses the game's own table of boost for each gear. Peak output and the Dyno page
  always show full boost.
- **Dyno.** The curves are calculated from the game's engine data at full throttle and full boost,
  before losses in the gearbox and axles. Nitrous and turbo lag are not included.

## Known limits of 1.2.0

The [known limits](../README.md#known-limits) of the released version apply to 1.2.0 too, except for
its [known bugs](../README.md#known-bugs-in-110) and the lightest body weight: their fixes will come
with 1.2.0. New in 1.2.0:

- The big test drove each car for a few seconds and with one engine, one gearbox and one turbo and
  supercharger picked at random. It used each vehicle in the game's default version of it, as did the
  test of the body weight limits. So most of the possible swaps have still never been driven. One
  trailer, the frameless dump trailer, was left out: the game stops it with an error of its own.
- Gearboxes with a splitter or a high and low range behind them are not in the list. On BeamNG.drive
  0.41 these are five gearboxes, in trucks and the ATV.
- Electric cars keep their own gearing and have no launch control or boost per gear.
- A gearbox made for a very different car can gear the car far too short or too long. The gearing
  and gear sliders and the car's own final drives help with that.
- Boost per gear needs a turbo and a gearbox with fixed gears. A CVT has none, so it gets no gear
  sliders and no boost per gear.
- Only a few gearboxes from other mods have been driven. The rest were only checked for being readable.
  A car with one needs that mod to stay active.
- A build loaded on another car model also brings its swapped gearbox, launch control and boost per
  gear.
- A build code made with 1.2.0 loses its gearbox and its gear and launch settings in 1.1.0.
