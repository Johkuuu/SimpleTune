-- SimpleTune: the explanations behind the info icons of the part rows, the engine list
-- and the saved builds. Only data, in the same form as infoTexts.lua. A part row uses
-- the row's own name as the title.

local M = {}

local function part(text, note)
  return {text = text, note = note, tag = "rebuild"}
end

-- Keys are slot categories.
M.engine = {
  supercharger = part("Superchargers are chosen here. One is driven by the engine and adds power right from low revs.",
    "Its pressure can then be set on the Quick Tune page."),
  turbocharger = part("Turbos are chosen here. Bigger ones add more power, but take longer to spin up.",
    "Its boost can then be set on the Quick Tune page."),
  forcedInduction = part("Turbos and superchargers are chosen here. A turbo gives the most power at high revs, a supercharger works right from low revs.",
    "The boost can then be set on the Quick Tune page."),
  intake = part("Feeds the engine with air. A sport or race intake adds a little power, and some engines take their turbo or supercharger here."),
  ecu = part("The engine's computer. It often sets the rev limit, and race versions allow more revs."),
  internals = part("The inside of the engine: pistons, rods and crankshaft. Stronger parts survive more torque and revs.",
    "Adds no power, but it is what lets a strong tune live."),
  exhaust = {
    text = "A freer exhaust adds a little power and noise.", tag = "rebuild",
    points = {
      {"Straight Pipe", "One open pipe with no muffler, catalyst or resonator, for every engine. Much louder, with the sound of an open "
        .. "exhaust for your kind of engine and a crackle when you lift off at high revs. A diesel stays deep and doesn't crackle."},
      {"Power", "A few percent more at high revs. An engine without boost loses a little pull in the middle of its revs."},
      {"Turbo", "Spools up earlier and whistles louder. It still quiets the exhaust a little, a small turbo more than a big one."}
    },
    note = "The straight pipe changes no part, so the car is not rebuilt and looks the same. Its power shows in the output at the top right."
  },
  cooling = part("Keeps the engine from overheating under hard use.", "Adds no power."),
  oilpan = part("Keeps the engine oiled in hard corners and on steep slopes.", "Adds no power."),
  nitrous = part("A short power boost from a bottle, used with the game's nitrous key.", "Fit the system first, then a bottle."),
  turboKit = {
    text = "A custom exhaust manifold that takes any turbo of the game or of your other mods, on any engine.", tag = "rebuild",
    points = {
      {"Choice", "Every whole turbo of every car, from the smallest power gain at the top to the biggest at the bottom."},
      {"Fit", "The turbo keeps its own size, boost and sound. Its map is stretched to this engine's rev range, so a truck turbo "
        .. "on a small engine comes in late."},
      {"Compound", "Works together with the Belt Supercharger Kit, or with a supercharger the engine has itself."},
      {"Strength", "An engine built without boost can break from the extra torque. Fit stronger internals or turn on "
        .. "Indestructible engine in Quick Tune."}
    },
    note = "The order is an estimate. Made up by SimpleTune: no such manifold exists in the game, the car looks the same, and engine size plays no part. "
      .. "It takes the place of a turbo the engine has itself. A turbo whose boost is set by its own car's computer gets a middling boost."
  },
  superchargerKit = {
    text = "A custom bracket and belt drive that takes any supercharger of the game or of your other mods, on any engine.", tag = "rebuild",
    points = {
      {"Choice", "Every supercharger of every car, from the smallest power gain at the top to the biggest at the bottom."},
      {"Fit", "The supercharger keeps its own pulley ratio, so an engine that revs higher than the one it was made for gets more boost."},
      {"Compound", "Works together with the Custom Turbo Manifold, or with a turbo the engine has itself."},
      {"Strength", "An engine built without boost can break from the extra torque. Fit stronger internals or turn on "
        .. "Indestructible engine in Quick Tune."}
    },
    note = "The order is an estimate. Made up by SimpleTune: no such kit exists in the game and the car looks the same. "
      .. "It takes the place of a supercharger the engine has itself."
  }
}

M.drivetrain = {
  motor = part("The electric motors. A second motor on the other axle gives all-wheel drive.",
    "The power of all motors is set on the Quick Tune page."),
  gearbox = part("Manual, automatic, dual-clutch or sequential. Race gearboxes have closer gears.",
    "An automatic works with a torque converter, a manual with a clutch."),
  transferCase = part("Decides which wheels get the power.", "All-wheel drive also needs a front and a rear differential."),
  differential = part("Shares the power between the left and the right wheel. Open is calm, limited slip grips better out of corners, and welded or locked turns both wheels together, for drifting and off-road."),
  finalDrive = part("The last gear before the wheels. A higher number accelerates faster, a lower number gives more top speed.",
    "The front and rear one have to match on an all-wheel drive car."),
  clutch = part("Connects the engine to a manual gearbox. A lighter flywheel lets the engine rev up faster."),
  converter = part("Connects the engine to an automatic gearbox. A high stall one launches harder.")
}

M.tires = {
  tire = part("Softer and wider tires grip better.", "A tire has to fit the wheel, so other wheels offer other sizes."),
  wheel = part("The first number is the diameter, the second one the width in inches.", "Other wheels bring their own tires.")
}

M.suspension = {
  suspension = part("The arms that hold the wheels.", "Other ones can need other springs, shocks and wheels."),
  springs = part("Carry the car. Sport and race ones are stiffer and lower."),
  shocks = part("Keep the car from bouncing after a bump."),
  swaybar = part("Keeps the car flat in corners. Without one the car leans more."),
  brakes = part("Bigger brakes stop harder and stay cooler."),
  pads = part("Race pads work best when hot, basic ones when cold."),
  abs = part("Keeps the wheels from locking up under hard braking, so the car can still be steered.")
}

M.steering = {
  steering = part("The rack that turns the wheels. Quicker ones need less turning of the wheel, and drift or race ones let the wheels turn further."),
  box = part("The steering box that turns the wheels. Quicker ones need less turning of the wheel."),
  power = part("Helps to turn the wheels. Without it the steering is heavy at low speed.")
}

M.body = {
  wing = part("Pushes the rear wheels onto the road at speed."),
  splitter = part("Pushes the front wheels onto the road at speed."),
  underbody = part("Guides the air under and around the car."),
  seats = part("Taking out seats saves weight."),
  spare = part("Taking out the spare wheel saves weight."),
  cage = part("A roll cage makes the body stiffer and safer, but heavier."),
  cargo = part("Extra weight on or in the car.")
}

M.partsTab = {
  output = {title = "Output with these parts",
    text = "The most power and torque the engine makes with the parts fitted now, before the Quick Tune settings.",
    points = {{"Nitrous:", "The extra power while the nitrous is in use."}},
    note = "Calculated from the torque curve, not measured on the road."},
  lastChange = {title = "Last change",
    text = "How much power the part you chose last added or took away.",
    note = "Parts for strength or cooling show no change."},
  restore = {title = "Restore original parts", tag = "rebuild",
    text = "Puts back the engine parts this engine had before you changed them on this page."}
}

M.engineTab = {
  search = {title = "Engine list",
    text = "Every engine of the game and of your other mods, from all vehicles. Type a part of an engine's or vehicle's name to narrow the list, and click a row to select it.",
    points = {
      {"Search:", "Finds entries with all of the words in any order, such as \"etk i6\". The fuel works too."},
      {"Power:", "The bare engine, without turbo, supercharger or upgrades. With its intake and exhaust it can make a little less or more."},
      {"Weight:", "The bare engine. The car gets heavier or lighter by the difference to its own one."},
      {"From:", "The vehicle the engine comes from."}},
    note = "Rest the mouse on a row to see its redline. Drag a column's edge to resize it."},
  traffic = {title = "Traffic",
    text = "Also lists the simplified engines that traffic cars use. They drive the same but have few or no parts to choose from."},
  mods = {title = "Mods",
    text = "Also lists the engines of your other active mods, marked with \"(mod)\". The same switch shows or hides their turbos and superchargers in the two kits on Parts & Boost.",
    note = "Mods are made in many ways, so not every engine from one works in every car. A car with an engine from a mod needs that mod to stay active."},
  swap = {title = "Swap engine", tag = "rebuild",
    text = "Fits the selected engine to the car you are in and connects it to the car's own drivetrain.",
    points = {
      {"Weight:", "The car gets the new engine's weight, in the place of its own one. It handles and stops accordingly."},
      {"After that:", "The engine's own parts are on Parts & Boost and its tune on Quick Tune."},
      {"Restore original:", "Puts the car's own engine back."}},
    note = "Electric cars keep their motors."}
}

M.gearboxTab = {
  search = {title = "Gearbox list",
    text = "Every gearbox of the game and of your other mods, from all vehicles. Type a part of a gearbox's or vehicle's name to narrow the list, and click a row to select it.",
    points = {
      {"Search:", "Finds entries with all of the words in any order, such as \"etk manual\". The type works too, also as DCT."},
      {"Manual, sequential:", "Come with a clutch. A sequential one only shifts to the next gear."},
      {"Automatic, CVT:", "Come with a torque converter or a clutch that works by itself."},
      {"Dual clutch:", "Shifts by itself, or by hand without a clutch pedal."}},
    note = "Rest the mouse on a row to see its gear ratios. Truck gearboxes with a splitter or a high and low range are not listed."},
  traffic = {title = "Traffic",
    text = "Also lists the simplified gearboxes that traffic cars use."},
  mods = {title = "Mods",
    text = "Also lists the gearboxes of your other active mods, marked with \"(mod)\". The same switch is on the Engine Swap page.",
    note = "Mods are made in many ways, so not every gearbox from one works in every car. A car with a gearbox from a mod needs that mod to stay active."},
  swap = {title = "Swap gearbox", tag = "rebuild",
    text = "Fits the selected gearbox to the car you are in, behind its engine and in front of its own axles. The car keeps its axles and final drive, so another gearbox can gear it shorter or longer.",
    points = {
      {"Clutch:", "The car keeps its own clutch or torque converter if the new gearbox takes the same kind. Otherwise the other car's comes along, adjusted to this engine."},
      {"Shifting:", "The way it shifts comes with the gearbox, moved to revs that suit this engine."},
      {"After that:", "The ratio of every gear can be set on the Drivetrain page."},
      {"Restore original:", "Puts the car's own gearbox back."}},
    note = "The adjustments are simple rules made up by SimpleTune. The car's weight and its looks don't change, and a gear lever of the wrong kind stands still."}
}

M.presetsTab = {
  save = {title = "Save this build",
    text = "Saves the car as it is now under the name on the left: the engine with its parts, the gearbox, drivetrain, tires, suspension, steering, brakes, weight, aero and all slider settings.",
    points = {{"Overwrite:", "Shown when the name is already in use."}},
    note = "Builds are kept in the game's settings folder and stay when the game is closed."},
  paste = {title = "Paste build code",
    text = "Adds a build that somebody shared with you. Copy the whole code first, it starts with \"ST1-\", then click this button.",
    points = {{"After that:", "The build is in the list below. The car changes only when you press Load."}},
    note = "A code holds the names of the parts, not the parts themselves. A build made with another mod needs that mod."},
  list = {title = "Saved builds",
    text = "Rest the mouse on a name to see what a build holds.",
    points = {
      {"Load:", "On the same car model everything is fitted. On another car the engine comes along with its parts and tune, and so does a swapped gearbox. The rest of the car stays."},
      {"Tune only:", "Only the Quick Tune settings this car has, without rebuilding it."},
      {"Share:", "Puts the whole build on the clipboard as a short text to send to other SimpleTune players. The car's look is not part of a build: paint, body panels and the like."},
      {"Delete:", "Click twice to remove the build for good."}},
    note = "Engine builds fit any car with a combustion engine. Electric cars only take builds from electric cars."}
}

return M
