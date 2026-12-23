-- SimpleTune: the explanations behind the info icons of the settings and buttons.
-- Only data. Each entry: {title, text, points = {{label, text}, ...}, note, tag}.
-- tag: "live" works while driving, "rebuild" rebuilds the car. Parts are in partInfo.lua.

local M = {}

M.common = {
  stockSliders = {title = "Stock", tag = "live",
    text = "Puts the sliders of this section back to the car's own values.",
    note = "Fitted parts stay as they are."},
  restoreParts = {title = "Restore original parts", tag = "rebuild",
    text = "Puts back the parts this car had before you changed them on this page.",
    note = "The sliders stay as they are. The button lights up once a part has been changed."},
  parts = {title = "Parts", tag = "rebuild",
    text = "Every row is a place on the car that can take another part. Open a list to see what the game offers for this car and pick one.",
    points = {
      {"Rebuild:", "The car is put together again right where it stands, which also repairs it."},
      {"Sliders:", "Your slider settings are kept and applied to the new parts."},
      {"Info:", "The icon behind each row tells what that part does."}}}
}

M.quickTune = {
  output = {title = "Peak output",
    text = "The most power and torque the engine or motors make with the current parts and the settings on this page.",
    points = {
      {"Stock:", "The same parts without the settings on this page."},
      {"Motors:", "How many electric motors drive the car."}},
    note = "Calculated from the torque curve, not measured on the road."},
  presets = {title = "Power presets", tag = "live",
    text = "One click sets the Power slider.",
    points = {
      {"Stock:", "Undoes everything on this page: power, rev limit, limiter drop, boost and protection."},
      {"Street:", "125 %. Noticeably faster, and most engines survive it."},
      {"Track:", "160 %. Stock engines often break under the extra torque."},
      {"Insane:", "250 %. Needs strong parts or the Indestructible switch."}}},
  power = {title = "Power", tag = "live",
    text = "Multiplies the torque at every engine speed, so the power grows by the same share. 100 % is stock, and the slider goes from 50 to 300 %.",
    points = {
      {"More:", "Faster, but the extra torque can break the engine and spin the tires. A warning appears when the engine is at risk."},
      {"Tip:", "Fit stronger internals on Parts & Boost, or turn on the Indestructible switch below."}}},
  regen = {title = "Motor braking", tag = "live",
    text = "How hard the motors slow the car down and charge the battery when you lift off the throttle. 100 % is stock, 0 % lets the car roll freely.",
    note = "The game's own regeneration level still applies on top."},
  revLimit = {title = "Rev limit", tag = "live",
    text = "The engine speed at which the limiter stops the engine from revving higher. Moves in steps of 50 RPM.",
    points = {
      {"Higher:", "Lets you stay in a gear longer. It only helps if the engine still makes power up there."},
      {"Risk:", "Revs beyond what the engine was built for damage it. A warning appears when the limit is set too high."}}},
  revDrop = {title = "Limiter drop", tag = "live",
    text = "How far the revs fall after the limiter cuts the power, before the power comes back. The slider starts at the engine's own value and moves in steps of 10 RPM.",
    points = {
      {"0 RPM:", "The power returns as soon as the revs are back under the limit, so the engine holds the limit with a fast buzz."},
      {"Higher:", "The revs fall further on every cut, so the engine bounces on the limit slower and harder."}},
    note = "Engines whose own limiter fades the power out smoothly show 0 RPM. Moving the slider replaces the engine's own limiter with a simple cut-and-drop one."},
  turbo = {title = "Turbo boost", tag = "live",
    text = "The pressure the turbo may build before its wastegate opens. More boost means more torque where the turbo is working.",
    points = {
      {"Limit:", "A small turbo can't always reach a high setting. \"Now\" shows the pressure it really makes."},
      {"Risk:", "The extra torque stresses the engine just like the Power slider does."}},
    note = "How far the slider goes depends on the turbo. Other turbos are on Parts & Boost."},
  supercharger = {title = "Supercharger boost", tag = "live",
    text = "The pressure the supercharger makes, from 50 to 150 % of what it gives as fitted. It adds torque right from low revs.",
    note = "Other superchargers are on Parts & Boost."},
  boostNow = {title = "Boost now",
    text = "The pressure in the intake at this moment. Drive at full throttle to see what the engine really reaches.",
    note = "The unit is chosen on the Settings page."},
  indestructibleEngine = {title = "Indestructible engine", tag = "live",
    text = "The engine takes no damage from heat, revs, torque, water or crashes, so any tune can be driven flat out.",
    note = "Doesn't repair an engine that is already broken. Reset the vehicle for that."},
  indestructibleMotors = {title = "Indestructible motors", tag = "live",
    text = "The motors take no damage from crashes or overload.",
    note = "Doesn't repair a motor that is already broken. Reset the vehicle for that."}
}

M.launch = {
  launch = {title = "Launch control", tag = "live",
    text = "Holds the engine at the launch revs while the car stands still, so that it starts off with power instead of from idle.",
    points = {
      {"Hold:", "Hold the brake or the handbrake and press the throttle more than halfway. The clutch opens and the revs stay at the limit."},
      {"Start:", "Let go of the brake or the handbrake and keep the throttle down."},
      {"Clutch pedal:", "If you use your own clutch pedal, pressing it holds the revs too."}},
    note = "An automatic with a torque converter has no clutch to open, so it holds the revs only as far as the converter lets the engine rev."},
  launchRPM = {title = "Launch revs", tag = "live",
    text = "The revs that are held before the start, in steps of 50 RPM. The slider ends at the rev limit.",
    points = {
      {"Too low:", "The engine drops out of its power, and a turbo has no boost yet."},
      {"Too high:", "The tires spin."}},
    note = "Starts at half of the engine's own rev limit. That is a guess, not a tested value for this car."},
  boostPerGear = {title = "Turbo boost per gear", tag = "live",
    text = "How much of the Turbo boost on Quick Tune each gear gets. Less in the low gears keeps the tires from spinning, and the high gears still get all of it.",
    points = {{"Up to:", "The highest pressure the wastegate allows in that gear. The turbo may make less."}},
    note = "Peak output and the Dyno page show full boost. A supercharger has no wastegate, so its boost is the same in every gear."}
}

M.drivetrain = {
  summary = {title = "Driven wheels",
    text = "Which wheels get the power with the parts that are fitted now, and how many forward gears the gearbox has.",
    points = {{"Change it:", "Choose another transfer case, differential or gearbox under Parts."}},
    note = "\"stepless\" is a gearbox without fixed gears."},
  gearing = {title = "Gearing", tag = "live",
    text = "Makes all gears shorter or longer at once, like another final drive, from 60 to 160 %. 100 % is stock.",
    points = {
      {"Lower:", "Faster acceleration, less speed in each gear."},
      {"Higher:", "More top speed and lower revs when cruising, but slower acceleration."}}},
  topSpeed = {title = "Reaches",
    text = "The highest speed of the stepless gearbox at the engine's top revs, with the gearing set above.",
    note = "The car only gets there if the engine is strong enough to push it that fast."},
  gears = {title = "Gear ratios", tag = "live",
    text = "The ratio of each forward gear, from 60 to 160 % of stock, and the speed that gear reaches at the engine's top revs.",
    points = {
      {"Higher ratio:", "A shorter gear: pulls harder, but reaches less speed."},
      {"Lower ratio:", "A longer gear: more speed, but less pull."}},
    note = "Reverse stays stock. The Gearing slider moves all gears on top of this. Another gearbox starts from its own ratios."},
  rearPower = {title = "Power to the rear", tag = "live",
    text = "The share of the power that goes to the rear wheels, from 10 to 90 %. The rest goes to the front.",
    points = {
      {"More rear:", "Turns in better and can slide under power."},
      {"More front:", "More stable and easier to control."}},
    note = "With two motors the total power stays the same. Cars whose computer controls the split don't have this slider."}
}

M.tires = {
  grip = {title = "Tire grip", tag = "live",
    text = "Multiplies the grip of the tires on this axle, from 40 to 200 %. Works with any tires.",
    points = {
      {"Less rear:", "The rear slides more easily, good for drifting."},
      {"Less front:", "The car runs wide in corners."}}},
  pressure = {title = "Tire pressure", tag = "live",
    text = "The air pressure of the tires on this axle.",
    points = {
      {"Lower:", "A softer tire with a bigger footprint, but slow to respond. Good off-road and for drag launches."},
      {"Higher:", "A stiffer tire that reacts faster and rolls more easily."}}},
  stockGrip = {title = "Stock grip", tag = "live",
    text = "Puts the grip and pressure sliders back to the values of the fitted tires.",
    note = "The tires stay as they are."},
  types = {title = "Tire type", tag = "rebuild",
    text = "Fits one type of tire to all wheels at once, in the size of the wheels that are on the car. The lit button is fitted now.",
    points = {
      {"Standard:", "Everyday tires with modest grip."},
      {"Sport:", "Good grip on the road, also in the wet."},
      {"Race:", "The most grip on asphalt, but poor on dirt."},
      {"Drift:", "Made for controlled slides."},
      {"Drag:", "Huge grip when launching in a straight line."},
      {"Rally:", "For gravel and mixed roads."},
      {"Off-road:", "For mud, sand and rocks. Less grip on asphalt."}},
    note = "Only the types the game has for these wheels are shown. A name in brackets means that only that axle gets them."},
  restore = {title = "Restore original wheels and tires", tag = "rebuild",
    text = "Puts back the wheels and tires this car had before you changed them on this page.",
    note = "The grip and pressure sliders stay as they are."}
}

M.suspension = {
  presets = {title = "Suspension presets", tag = "live",
    text = "One click sets stiffness, damping, sway bars and height for both axles. Only Drift also changes a brake setting.",
    points = {
      {"Comfort:", "Soft and quiet, leans more in corners."},
      {"Sport:", "Firmer and about 2 cm lower."},
      {"Track:", "Hard and about 4 cm lower. Only for smooth roads."},
      {"Drift:", "A stiff, flat front and a softer rear with a weak sway bar, about 3 cm lower, and a handbrake at 250 % to "
        .. "kick the rear out. Meant for rear-wheel drive."},
      {"Off-road:", "About 6 cm higher, and the wheels move more freely."},
      {"Stock:", "Resets all sliders of this section, also the brakes."}}},
  stiffness = {title = "Spring stiffness", tag = "live",
    text = "How hard the springs of this axle are, from 50 to 250 %. Hardly changes the height.",
    points = {
      {"Stiffer:", "The car reacts faster and leans less, but jumps more on bumps."},
      {"Softer:", "More comfort and more grip on rough roads."}}},
  damping = {title = "Damping", tag = "live",
    text = "How strongly the shock absorbers of this axle calm the springs down, from 50 to 200 %.",
    points = {{"Tip:", "Raise it together with the stiffness. Too little lets the car bounce, too much makes it skip over bumps."}}},
  antiRoll = {title = "Sway bar", tag = "live",
    text = "How strongly the left and right wheel of this axle are tied together to keep the car flat, from 0 to 300 %.",
    points = {
      {"Stiffer rear:", "The car turns in more and the rear gets lighter."},
      {"Stiffer front:", "More stable, the car runs wide earlier."}},
    note = "0 % works like no sway bar at all."},
  height = {title = "Ride height", tag = "live",
    text = "Lowers this axle by up to 6 cm or lifts it by up to 10 cm.",
    points = {
      {"Lower:", "Less lean and a better hold on smooth roads, but the car touches down sooner."},
      {"Higher:", "More room for bumps and off-road driving."}},
    note = "The numbers are approximate."},
  brakeForce = {title = "Brake force", tag = "live",
    text = "How hard all brakes work, from 50 to 200 %.",
    note = "The tires need enough grip to make use of it. With too much the wheels lock up."},
  brakeBias = {title = "Brake balance", tag = "live",
    text = "Splits the braking between the front and rear wheels. The slider shows the front's share, the rest goes to the rear: 60 % front means 40 % rear.",
    points = {
      {"More front:", "Stable when braking, but the front can lock up and slide straight on."},
      {"Less front:", "The car turns in under braking. With too little it spins."}}},
  handbrake = {title = "Handbrake", tag = "live",
    text = "How hard the handbrake works, from 50 to 300 %.",
    note = "A stronger one locks the wheels more easily, for example to start a drift."},
  restore = {title = "Restore original suspension and brakes", tag = "rebuild",
    text = "Puts back the suspension and brake parts this car had before you changed them on this page.",
    note = "Also puts back wheels and tires that were changed after the suspension they are mounted on. The sliders stay as they are."}
}

M.steering = {
  alignment = {title = "Wheel alignment", tag = "rebuild",
    text = "The angles of the wheels, which decide how the car answers the steering. These are the game's own settings for the "
      .. "suspension fitted now, each within the game's own limits.",
    points = {
      {"Scale:", "Most go from -100 to +100 %, as in the game's tuning menu. Which end is which depends on the car, so watch the wheels."},
      {"Rebuild:", "The car is put together again when you let go of a slider, which also repairs it."}},
    note = "Another suspension can have other settings. A setting the new one doesn't have is dropped."},
  stock = {title = "Stock alignment", tag = "rebuild",
    text = "Puts every slider of this section back to what the car had before you changed the alignment.",
    note = "Fitted parts stay as they are."},
  trim = {title = "Steering trim", tag = "rebuild",
    text = "Moves the middle of the steering a little to the left or right.",
    note = "Only needed if the car pulls to one side with the wheel held straight."},
  toe = {title = "Toe", tag = "rebuild",
    text = "Whether the two wheels of this axle point slightly towards each other or apart, seen from above.",
    points = {
      {"Front, apart:", "The car turns in more eagerly, but wanders on the straight."},
      {"Front, together:", "Calm on the straight, lazier into corners."},
      {"Rear, together:", "A stable rear with more grip. Apart makes it loose."}},
    note = "A lot of toe wears speed off on the straight."},
  camber = {title = "Camber", tag = "rebuild",
    text = "How far the wheels of this axle lean in or out at the top, seen from the front.",
    points = {
      {"Leaning in:", "More grip in corners, a little less for braking and pulling away."},
      {"Upright:", "The most grip in a straight line."}},
    note = "Drift cars lean the front wheels in a lot and keep the rear ones nearly upright."},
  caster = {title = "Caster", tag = "rebuild",
    text = "How far the steering axis leans back, like the fork of a bicycle.",
    points = {
      {"More:", "The steering centers itself more strongly and the outer wheel leans into the corner. Good for drifting."},
      {"Less:", "Lighter steering that centers itself less."}}},
  ackermann = {title = "Ackermann", tag = "rebuild",
    text = "How much more the inner front wheel turns than the outer one in a corner.",
    points = {
      {"More:", "Tight corners at low speed go more easily."},
      {"Less:", "Both wheels stay closer to parallel, which holds better at large drift angles."}}},
  trackWidth = {title = "Track width", tag = "rebuild",
    text = "How far apart the two wheels of this axle stand.",
    points = {{"Wider:", "The car leans less and is harder to tip over."}}},
  trackBar = {title = "Track bar", tag = "rebuild",
    text = "Moves the axle a little to the left or right under the car.",
    note = "Use it to center the axle after changing the ride height."},
  other = {title = "Alignment setting", tag = "rebuild",
    text = "One of the game's own alignment settings for this suspension, within the game's limits."},
  restore = {title = "Restore original steering", tag = "rebuild",
    text = "Puts back the steering parts this car had before you changed them on this page.",
    note = "The alignment sliders stay as they are."}
}

M.body = {
  summary = {title = "Weight",
    text = "What the car weighs with the settings on this page, and how much of that rests on the front wheels.",
    points = {{"Stock:", "The weight without the Body weight slider. A swapped engine counts with its own weight."}},
    note = "Without the driver. Parts fitted on this page are already included."},
  weight = {title = "Body weight", tag = "live",
    text = "Makes everything except the wheels lighter or heavier. 100 % is stock.",
    points = {
      {"Lighter:", "The car accelerates, brakes and turns better."},
      {"Heavier:", "More grip for a pickup's rear wheels, and more to stop."}},
    note = "How light it can get depends on the car."},
  balance = {title = "Weight to the front", tag = "live",
    text = "Moves weight between the front and rear wheels without changing the total. 0 % is stock.",
    points = {
      {"To the front:", "More stable, and front-wheel drive grips better."},
      {"To the rear:", "Rear-wheel drive grips better, and the car turns in more easily."}},
    note = "How far it goes depends on the car. A lightened body has less weight left to move."},
  downforceFront = {title = "Front downforce", tag = "live",
    text = "Air pushes the front wheels onto the road, with the force of this weight at 160 km/h (100 mph).",
    points = {{"More:", "The front grips better in fast corners."}},
    note = "It grows quickly with speed and adds some air resistance. Nothing happens at a standstill."},
  downforceRear = {title = "Rear downforce", tag = "live",
    text = "Air pushes the rear wheels onto the road, with the force of this weight at 160 km/h (100 mph).",
    points = {{"More:", "Keeps the rear stable in fast corners and under power."}},
    note = "It grows quickly with speed and adds some air resistance. Nothing happens at a standstill."},
  drag = {title = "Air resistance", tag = "live",
    text = "How hard the air holds the car back, from 50 to 200 %.",
    points = {{"Less:", "More top speed and better acceleration at high speed."}},
    note = "The number is approximate."},
  restore = {title = "Restore original body parts", tag = "rebuild",
    text = "Puts back the aero parts and removable weight this car had before you changed them on this page.",
    note = "The sliders stay as they are."}
}

M.liveData = {
  engine = {title = "Engine",
    text = "What the engine does right now, read from the game's own engine simulation ten times per second.",
    points = {
      {"Power and torque:", "What the engine makes at this moment, after its own friction. The ring is full at the peak output shown on Quick Tune."},
      {"Boost:", "Turbo and supercharger pressure together. Only shown when one is fitted."},
      {"Throttle:", "How far the engine's throttle is open, including what the idle control adds."},
      {"Engine load:", "How hard the engine works, from 0 to 100 %, as the game calculates it."}},
    note = "Power is calculated from torque and revs, the way the game does it, not measured at the wheels. Revving in neutral shows little power, because nothing holds the engine back, and it goes below zero while the engine brakes."},
  motors = {title = "Motors",
    text = "What the electric motors do right now, read from the game's own simulation ten times per second.",
    points = {
      {"Power and torque:", "All motors together. The ring is full at the peak output shown on Quick Tune."},
      {"Throttle:", "How far the pedal is pressed."}}},
  heat = {title = "Temperatures and fuel",
    text = "The engine's temperatures as the game simulates them, and the fuel left in the tank.",
    points = {
      {"Coolant:", "Turns yellow above 120 °C, where the game starts to damage the engine. Air-cooled engines have none."},
      {"Oil:", "Turns yellow above 150 °C, where the oil starts to damage the engine."},
      {"Exhaust:", "The temperature of the exhaust gas. It rises under load and falls when the engine idles."}},
    note = "The game does not simulate the air-fuel ratio, so there is no gauge for it."},
  battery = {title = "Battery",
    text = "The charge left in the battery."},
  pinned = {title = "Gauges on the screen",
    text = "Click a gauge on this page to pin it to the screen. It stays there while you drive, also when the SimpleTune window is closed.",
    points = {
      {"Move:", "Drag the gauge."},
      {"Resize:", "Drag its lower right corner."},
      {"Remove:", "Click the x in its corner, or click the gauge on this page again."}},
    note = "Pinned gauges, their places and sizes are kept for the next time you play. They hide while a game menu is open."}
}

M.dyno = {
  chart = {title = "Power and torque",
    text = "What the engine makes at full throttle over its revs, before losses in the gearbox and axles. The curves follow every slider and part right away.",
    points = {
      {"Orange:", "Power, on the left axis."},
      {"White:", "Torque, on the right axis."},
      {"Faint:", "The same two for what you compare with."},
      {"Dots:", "What the engine really made while you drove at full throttle with this page open. A new run draws over them, a change to the engine clears them."},
      {"Grey line:", "The engine's revs right now."}},
    note = "The curves are calculated from the game's own engine data with full boost and without nitrous. The dots lie below them while a turbo builds its boost and in thin mountain air, and above them with nitrous. There are none while traction control holds the throttle back. Several electric motors are added up at the same motor speed."},
  compare = {title = "Before",
    text = "Chooses the faint curves, the ones to compare with.",
    points = {
      {"As it came:", "The car's engine before SimpleTune changed any part. Missing if the car was already changed when you got it."},
      {"Without tune:", "The parts fitted now, with every slider at stock. Shows what the sliders do."},
      {"Kept curve:", "The one you kept with the button."}}},
  keep = {title = "Keep curve",
    text = "Remembers the bright curves as they are now, to compare the next change with. They stay when you change parts or get another car.",
    note = "One curve is kept at a time, until you close the game."}
}

M.settings = {
  units = {title = "Units",
    text = "The units SimpleTune shows its numbers in. \"Game\" marks the unit set in the game's own options. Until you choose another one, SimpleTune uses that and changes with the game's options.",
    points = {
      {"Pressure:", "Boost and tire pressure. 1 bar is about 14.5 psi."},
      {"Power:", "bhp is what the game's engine simulation uses. Metric hp is about 1.4 % more, kW about 25 % less."},
      {"Temperature:", "The engine temperatures on the Live Data page."},
      {"Length and speed:", "Ride height in cm or inches, top speed in km/h or mph."}},
    note = "Only what is shown changes. Tunes and saved setups stay the same."},
  followGame = {title = "Use game units",
    text = "Sets every unit on this page back to the one marked \"Game\", so they follow the game's own options again."}
}

return M
