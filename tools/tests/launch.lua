-- SimpleTune: launch control on every type of gearbox, and the turbo boost of single gears. About 4 minutes.

local readCar = [[
  local e, v = powertrain.getDevice("mainEngine"), electrics.values
  return {rpm = e.outputAV1 * 9.5493, gear = v.gearIndex, speed = v.wheelspeed, moving = obj:getVelocity():length(), boost = v.turboBoost or 0, isLimited = e.isTempRevLimiterActive,
    brakeOverride = v.brakeOverride, state = require("simpleTune/launchControl").getState(), clutch = v.clutchRatio, throttle = v.throttle}]]

local function read(t) return t.car(readCar) end

local function press(t, pedals)
  local code = {}
  for _, name in ipairs({"throttle", "brake", "parkingbrake", "clutch"}) do
    table.insert(code, string.format('input.event("%s", %s, 2)', name, pedals[name] or 0))
  end
  t.car(table.concat(code, " "))
end

local function restart(t, mode)
  press(t, {})
  t.car('obj:requestReset(RESET_PHYSICS) return 1')
  t.sleep(1.5)
  t.car(string.format([[controller.mainController.setGearboxMode("%s")
    pcall(function() controller.getController("driveModes").setDriveMode("off") end)]], mode or "arcade"))
end

-- Lowest and highest revs and the highest boost and speed over some seconds.
local function watch(t, seconds)
  local clock, seen = hptimer(), {low = math.huge, high = 0, boost = 0, moving = 0, sum = 0, count = 0}
  while clock:stop() / 1000 < seconds do
    local car = read(t)
    seen.low, seen.high = math.min(seen.low, car.rpm), math.max(seen.high, car.rpm)
    seen.boost, seen.moving = math.max(seen.boost, car.boost), math.max(seen.moving, car.moving)
    seen.sum, seen.count = seen.sum + car.rpm, seen.count + 1
  end
  seen.mean = seen.sum / seen.count
  return seen
end

-- Holds the car in one of these ways and lets it go. The game lets the handbrake of a car that
-- has just spawned go with the first throttle, so that comes before.
local ways = {
  {"throttle, then brake", first = {throttle = 1}, wait = 0.15, held = {throttle = 1, brake = 1}},
  {"brake, then throttle", first = {brake = 1}, wait = 0.3, held = {throttle = 1, brake = 1}},
  {"brake until it drives back, then throttle", first = {brake = 1}, wait = 0.8, held = {throttle = 1, brake = 1}},
  {"handbrake", before = {throttle = 0.6, parkingbrake = 1}, first = {parkingbrake = 1}, wait = 1, held = {throttle = 1, parkingbrake = 1}}
}

-- reach: the share of the launch revs that must be reached; below 1 for a torque converter.
local function checkLaunch(t, name, way, revs, reach)
  local what = name .. ", " .. way[1]
  restart(t)
  if way.before then press(t, way.before) t.sleep(0.2) end
  press(t, way.first)
  t.sleep(way.wait)
  press(t, way.held)
  t.sleep(2.5)
  local held, car = watch(t, 1.5), read(t)
  t.note(string.format("%s: %.0f to %.0f RPM, boost %.1f psi, speed %.2f m/s, gear %s", what, held.low, held.high, held.boost, held.moving, tostring(car.gear)))
  t.equal(what .. ": state", car.state, "holding")
  t.check(what .. ": a forward gear", car.gear >= 1, car.gear)
  t.check(what .. ": the car stands", held.moving < 1, held.moving)
  t.check(what .. ": not above the launch revs", held.high < revs * 1.12, held.high)
  t.check(what .. ": reaches the launch revs", held.mean > revs * reach, held.mean)
  press(t, {throttle = 1})
  t.sleep(0.2)
  car = read(t)
  t.equal(what .. ": let go", car.state, "ready")
  t.check(what .. ": the limiter is off again", not car.isLimited)
  t.equal(what .. ": the brake is free", car.brakeOverride, nil)
  t.sleep(2.8)
  car = read(t)
  t.note(string.format("%s: %.0f km/h after 3 s, gear %s", what, car.speed * 3.6, tostring(car.gear)))
  t.check(what .. ": it drives off", car.speed > 5, car.speed)
  t.check(what .. ": the revs are free", car.gear > 1 or car.rpm > revs, car.rpm)
end

local function checkCar(t, name, model, config, reach)
  t.spawn(model, config)
  local stock = t.state().info.stock
  t.check(name .. ": launch control is offered", stock.launch)
  local revs = math.floor(stock.revLimit * 0.6 / 50) * 50
  t.tune({launch = true, launchRPM = revs})
  for _, way in ipairs(ways) do checkLaunch(t, name, way, revs, reach) end
end

return {
  {name = "Launch: the page", run = function(t)
    t.spawn("covet", "turbo")
    simpleTune_tuner.resetLaunch() -- the last run may have left something
    t.tab("launch")
    t.shot("launch stock")
    t.click("Launch control")
    t.sleep(0.3)
    t.check("switched on", simpleTune_tuner.getSettings().launch)
    t.equal("the car is ready", read(t).state, "ready")
    t.drag("##simpleTuneSliderLaunch revs", 0.3, 0.8)
    t.drag("##simpleTuneSliderGear 1##boost", 0.9, 0.4)
    t.sleep(0.3)
    local settings = simpleTune_tuner.getSettings()
    t.check("launch revs", settings.launchRPM and settings.launchRPM % 50 == 0, settings.launchRPM)
    t.near("boost in 1st gear", settings.boostGear1, 0.4, 0.05)
    t.shot("launch set")
    t.tune({power = 1.2})
    t.tune(nil)
    t.check("Stock on Quick Tune leaves the page alone", simpleTune_tuner.getSettings().launch and simpleTune_tuner.getSettings().boostGear1)
    t.tab("launch")
    t.scroll("Launch control", -20)
    t.shot("launch scrolled down")
    t.click("Stock##launch")
    t.sleep(0.3)
    settings = simpleTune_tuner.getSettings()
    t.check("Stock clears it", not settings.launch and not settings.launchRPM and not settings.boostGear1)
    t.equal("off in the car", read(t).state, nil)
  end},
  {name = "Launch: settings are checked, saved and shared", run = function(t)
    simpleTune_tuner.change({launch = "yes", launchRPM = 0 / 0, boostGear1 = -3, boostGear2 = 7, boostGear3 = "x", boostGear99 = 0.5})
    local settings = simpleTune_tuner.getSettings()
    t.check("nonsense is left out", not settings.launch and not settings.launchRPM and not settings.boostGear2 and not settings.boostGear3 and not settings.boostGear99)
    t.equal("the lowest boost", settings.boostGear1, 0)
    t.tune({launch = true, launchRPM = 4200, boostGear1 = 0.55})
    local buildCode = require("simpleTune/share/buildCode")
    local setup = buildCode.toSetup(buildCode.fromSetup({name = "Launch", engine = t.state().info.displayName,
      settings = simpleTune_tuner.getSettings(), build = simpleTune_builds.getCurrent()}))
    t.equal("a build code carries the switch", setup.settings.launch, true)
    t.near("and the revs", setup.settings.launchRPM, 4200)
    t.near("and the boost", setup.settings.boostGear1, 0.55)
    t.spawn("vivace", "vivace_160_M")
    simpleTune_tuner.setEngine(setup.settings)
    t.check("an engine without a turbo takes no boost", not simpleTune_tuner.getSettings().boostGear1 or t.state().info.hasTurbocharger)
    t.tab("launch")
    t.shot("launch vivace")
    t.spawn("vivace", "vivace_E")
    simpleTune_tuner.setEngine(setup.settings)
    t.check("an electric car takes none of it", not simpleTune_tuner.getSettings().launch)
    t.tab("launch")
    t.shot("launch electric")
  end},
  {name = "Launch: manual", run = function(t) checkCar(t, "manual", "vivace", "vivace_160_M", 0.85) end},
  {name = "Launch: dual clutch", run = function(t) checkCar(t, "DCT", "vivace", "vivace_S_270_DCT", 0.85) end},
  {name = "Launch: sequential", run = function(t) checkCar(t, "sequential", "sbr", "track", 0.85) end},
  {name = "Launch: automatic", run = function(t) checkCar(t, "automatic", "etk800", "844_250_A", 0.3) end},
  {name = "Launch: CVT", run = function(t) checkCar(t, "CVT", "sunburst2", "base_CVT", 0.3) end},
  {name = "Launch: clutch pedal, no limiter, and when it stays out of the way", run = function(t)
    t.spawn("covet", "turbo")
    t.tune({launch = true, launchRPM = 4000})
    restart(t, "realistic")
    t.car('controller.mainController.shiftToGearIndex(1)')
    t.sleep(1)
    press(t, {throttle = 1, clutch = 1})
    t.sleep(1.5)
    local held = watch(t, 1)
    t.check("the clutch pedal holds the revs", held.mean > 3400 and held.high < 4500, held.low .. " " .. held.high)
    press(t, {throttle = 1})
    t.sleep(2)
    t.check("and starts the car", read(t).speed > 4, read(t).speed)

    t.car('local e = powertrain.getDevice("mainEngine") e.hasRevLimiter = false rawset(_G, "launchTestLimiter", e.applyRevLimiter)')
    checkLaunch(t, "without a limiter", ways[1], 4000, 0.85)
    t.check("the engine's own function is back", t.car('return powertrain.getDevice("mainEngine").applyRevLimiter == rawget(_G, "launchTestLimiter")'))

    t.tune({launch = false})
    restart(t)
    press(t, ways[1].first)
    t.sleep(0.15)
    press(t, ways[1].held)
    t.sleep(2)
    held = watch(t, 1)
    t.check("switched off it does nothing", held.mean > 4600, held.mean)

    t.tune({launch = true})
    restart(t)
    press(t, {throttle = 1})
    t.sleep(5)
    press(t, {throttle = 1, parkingbrake = 1})
    t.sleep(0.3)
    t.equal("a handbrake turn at speed is left alone", read(t).state, "ready")
    t.equal("and the brake too", read(t).brakeOverride, nil)
    press(t, {brake = 1})
  end},
  {name = "Boost per gear: driving", run = function(t)
    t.spawn("covet", "turbo")
    local settling = 0.6 -- seconds
    local function drive(what)
      restart(t)
      press(t, {throttle = 1})
      local clock, boost, text, second = hptimer(), {}, {}, {}
      local lastGear, inGear = 0, hptimer()
      while clock:stop() / 1000 < 24 do
        local car = read(t)
        if car.gear ~= lastGear or car.clutch < 1 then lastGear, inGear = car.gear, hptimer() end
        local time = inGear:stop() / 1000
        if car.gear == 2 and time >= #second * 0.2 then table.insert(second, string.format("%.1f", car.boost)) end
        -- A turbo that is still spinning from the gear before slows down in its own time.
        if car.gear > 0 and time > settling then boost[car.gear] = math.max(boost[car.gear] or 0, car.boost) end
      end
      press(t, {brake = 1})
      for gear = 1, 5 do text[gear] = string.format("%.1f", boost[gear] or -1) end
      t.note(what .. ", highest psi in each gear: " .. table.concat(text, " ") .. "; 2nd gear every 0.2 s: " .. table.concat(second, " "))
      return boost
    end
    local full = simpleTune_tuner.getRanges().turboPSI.stock
    local stock = drive("stock")
    t.tune({boostGear2 = 0.5, boostGear3 = 0.7})
    local set = drive("2nd at 50 %, 3rd at 70 %")
    t.check("2nd gear is held down", set[2] < full * 0.62, set[2])
    t.check("3rd gear is held down", set[3] < full * 0.82 and set[3] > full * 0.55, set[3])
    t.near("4th gear gets all of it", set[4], stock[4], 0.08)
    local higher = simpleTune_tuner.getRanges().turboPSI.max
    t.tune({turboPSI = higher, boostGear2 = 0.5})
    t.note("full boost now " .. higher)
    set = drive("more boost, 2nd at 50 %")
    t.check("the share follows the Turbo boost slider", set[2] < higher * 0.62, set[2])
    simpleTune_tuner.resetLaunch()
    t.tune(nil)
    set = drive("stock again")
    t.near("stock again, 2nd gear", set[2], stock[2], 0.05)
  end}
}
