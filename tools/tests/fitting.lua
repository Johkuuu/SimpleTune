-- SimpleTune: what has to be fitted to an engine that was swapped in or got a kit: the
-- radiator, the torque converter, the launch revs, the anti-lag. Takes about 4 minutes, as
-- cars are driven with engines far from their own. Needs a dry road.

local readCar = [[
  local e, g, c = powertrain.getDevice("mainEngine"), powertrain.getDevice("gearbox"), v.data.torqueConverter or {}
  local r = {rpm = e.outputAV1 * 30 / math.pi, idle = e.idleRPM, gear = g.gearIndex or 0, speed = electrics.values.wheelspeed or 0,
    cooling = (v.data.mainEngine.radiatorArea or 0) * (v.data.mainEngine.radiatorEffectiveness or 0), antiLag = 0,
    diameter = c.converterDiameter, inertia = c.additionalEngineInertia, frame = electrics.values.simpleTuneTestFrames}
  for _, row in pairs(v.data.controller or {}) do
    if type(row) == "table" and row.fileName == "powertrainControl/antiLag" then r.antiLag = r.antiLag + 1 end
  end
  return r]]

local function getCar(t) return t.car(readCar) end

local function swap(t, folder, part)
  t.loadCatalog()
  local engine = simpleTune_catalog.findEngine(folder, part)
  if not engine then error("no engine " .. folder .. "/" .. part, 0) end
  local vehicleId = t.state().vehicleId
  local info = t.rebuild("engine " .. part, function() simpleTune_swapper.swap(vehicleId, engine) end)
  t.check(part .. ": applied", info.swap and info.swap.applied)
  t.sleep(2)
end

local function restore(t)
  local vehicleId = t.state().vehicleId
  t.rebuild("the own engine", function() simpleTune_swapper.restore(vehicleId) end)
end

-- Full throttle from a standstill, then to a stop. Returns {speed, gear} at the end of it.
local function drive(t, what, seconds)
  t.drive(seconds)
  local car = getCar(t)
  t.note(string.format("%s: %.0f km/h in gear %d after %d s", what, car.speed * 3.6, car.gear, seconds))
  t.wait(what .. ": it stops", function() return getCar(t).speed < 0.5 end, 40)
  t.sleep(1)
  local after = getCar(t)
  t.check(what .. ": the engine still runs", after.rpm > after.idle * 0.6, after.rpm)
  return car
end

local function getStrongestTurbo()
  local strongest
  for _, unit in ipairs(simpleTune_catalog.getBoostUnits("turbocharger")) do
    if not unit.mod and (not strongest or (unit.gain or 0) > (strongest.gain or 0)) then strongest = unit end
  end
  return strongest
end

local bhpPerKW = 1.34102
local leastCooling = 20 -- radiator area x effectiveness per kW, see swap/cooling.lua

return {
  {name = "Fitting: a kit gets the cooling it needs", run = function(t)
    t.loadCatalog()
    t.spawn("covet", "15zxi_M")
    local own, ownPower = getCar(t), t.state().result.power / bhpPerKW
    local unit, vehicleId = getStrongestTurbo(), t.state().vehicleId
    local vehicleConfig = require("simpleTune/vehicleConfig")
    t.rebuild("the kit", function()
      local entry = vehicleConfig.getEntry(vehicleId)
      entry.kits = {turbocharger = {id = unit.id, folder = unit.folder, part = unit.part, name = unit.displayName}}
      vehicleConfig.save(vehicleId, entry)
    end)
    local car, power = getCar(t), t.state().result.power / bhpPerKW
    t.note(string.format("own %.1f per kW at %.0f kW, with %s %.1f per kW at %.0f kW", own.cooling / ownPower, ownPower, unit.id, car.cooling / power, power))
    t.check("the kit adds power", power > ownPower * 1.2, power)
    t.check("the radiator is good enough", car.cooling / power >= leastCooling, car.cooling / power)
    t.rebuild("without the kit", function()
      local entry = vehicleConfig.getEntry(vehicleId)
      entry.kits = nil
      vehicleConfig.save(vehicleId, entry)
    end)
    t.near("the own radiator again", getCar(t).cooling, own.cooling, 0.0001)
  end},
  {name = "Fitting: a dual-clutch gearbox holds the new torque", run = function(t)
    local drivetrainMatch = require("simpleTune/swap/drivetrainMatch")
    local vehicle = {mainEngine = {torque = {{"rpm", "torque"}, {0, 0}, {1000, 400}, {6000, 400}}, maxRPM = 6000}, gearbox = {lockTorque = 300}}
    drivetrainMatch.applyTorque(vehicle, {torque = 200, redline = 6000})
    t.near("a given strength grows with the torque", vehicle.gearbox.lockTorque, 600, 0.01)
    vehicle.gearbox.lockTorque = nil
    drivetrainMatch.applyTorque(vehicle, {torque = 200, redline = 6000})
    t.check("one that is left to the game stays so", vehicle.gearbox.lockTorque == nil)
  end},
  {name = "Fitting: a small engine moves an automatic truck", run = function(t)
    t.spawn("us_semi", "t83_long")
    local own = getCar(t)
    for _, donor in ipairs({{"utv", "utv_engine_i3_900"}, {"covet", "covet_engine_dohc"}}) do
      swap(t, donor[1], donor[2])
      local car = getCar(t)
      t.note(string.format("%s: converter %.3f m, %.3f kg m2, own %.3f m, %.3f kg m2", donor[2], car.diameter, car.inertia or 0, own.diameter, own.inertia or 0))
      t.check(donor[2] .. ": a smaller converter", car.diameter < own.diameter, car.diameter)
      t.check(donor[2] .. ": it drives", drive(t, donor[2], 12).speed > 1.5)
    end
    swap(t, "scintilla", "scintilla_engine_5.0_v10")
    t.note("with the V10: " .. getCar(t).diameter)
    restore(t)
    t.near("the own converter again", getCar(t).diameter, own.diameter, 0.0001)
  end},
  {name = "Fitting: a strong engine keeps a small car's converter", run = function(t)
    t.spawn("etk800", "844_250_A")
    local own = getCar(t)
    swap(t, "us_semi", "us_semi_engine_V8")
    t.near("the converter", getCar(t).diameter, own.diameter, 0.0001)
  end},
  {name = "Fitting: a truck engine gets every kind of gearbox out of first gear", run = function(t)
    for _, car in ipairs({{"vivace", "vivace_S_270_DCT"}, {"covet", "15zxi_M"}}) do
      t.spawn(car[1], car[2])
      t.check(car[2] .. ", its own engine: it shifts up", drive(t, car[2] .. ", its own engine", 8).gear > 1)
      swap(t, "us_semi", "us_semi_engine_V8")
      t.check(car[2] .. " with a truck engine: it shifts up", drive(t, car[2] .. " with a truck engine", 8).gear > 1)
    end
  end},
  {name = "Fitting: a truck engine and an automatic in a small car", run = function(t)
    t.spawn("covet", "15zxi_M")
    swap(t, "us_semi", "us_semi_engine_V8")
    local gearbox, vehicleId = simpleTune_catalog.findGearbox("us_semi", "us_semi_transmission_5A"), t.state().vehicleId
    t.rebuild("the gearbox", function() simpleTune_swapper.swapGearbox(vehicleId, gearbox) end)
    t.sleep(2)
    t.car([[input.event("parkingbrake", 0, 2) controller.mainController.setGearboxMode("realistic") controller.mainController.shiftToGearIndex(2)]])
    t.sleep(3)
    t.note(string.format("converter %.3f m, idling in drive for 3 s: %.0f km/h", getCar(t).diameter, getCar(t).speed * 3.6))
    t.check("it drives", drive(t, "with both", 8).speed > 5)
  end},
  {name = "Fitting: anti-lag needs a turbo", run = function(t)
    t.spawn("sunburst2", "rally_pro_asphalt")
    t.equal("the car's own anti-lag", getCar(t).antiLag, 1)
    swap(t, "covet", "covet_engine_dohc")
    t.equal("none without a turbo", getCar(t).antiLag, 0)
    -- Arms it, as at full throttle above 5000 RPM, and lets go while the car still rolls fast.
    t.drive(6)
    t.sleep(1)
    t.check("the car still answers", getCar(t).rpm > 0)
    restore(t)
    t.equal("back with the own engine", getCar(t).antiLag, 1)
  end}
}
