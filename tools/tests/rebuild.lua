-- SimpleTune: what a car runs after it was rebuilt, whether the player is in it or not, what happens
-- if the physics of another car blow up, and numbers no car can take. About 2 minutes.

-- What the car was sent since it was built, by kind.
local readApplied = [[return require("simpleTune/upvalues").find(simpleTuneVlua.applyTune, "applied")]]
-- Pressure at which the wastegate opens in 1st gear and in the others, and how hard the exhaust drives the turbine.
local readTurbo = [[
  local upvalues, turbo = require("simpleTune/upvalues"), powertrain.getDevice("mainEngine").turbocharger
  local curve = upvalues.find(turbo.updateFixedStep, "turbo").turboExhaustCurve
  return {start = upvalues.find(turbo.updateGFX, "wastegateStart")[1], drive = curve[3000],
    stockStart = upvalues.find(turbo.updateGFX, "maxWastegateStart")}]]
local getMass = "local mass = 0 for _, node in pairs(v.data.nodes) do mass = mass + obj:getNodeMass(node.cid) end return mass"

local function changeAll()
  simpleTune_tuner.change({power = 1.4})
  simpleTune_tireTuner.change({gripFront = 1.2})
  simpleTune_chassisTuner.change({brakeForce = 1.3})
  simpleTune_bodyTuner.change({weight = 1.2})
end

local function checkAll(t, what, applied)
  t.near(what .. ": power", (applied.tune or {}).power, 1.4)
  t.near(what .. ": grip", (applied.tires or {}).gripFront, 1.2)
  t.near(what .. ": brakes", (applied.chassis or {}).brakeForce, 1.3)
  t.near(what .. ": weight", (applied.body or {}).weight, 1.2)
end

-- Asks any car, not only the player's.
local function ask(t, vehicle, code)
  rawset(_G, "simpleTuneTestAnswer", nil)
  vehicle:queueLuaCommand(string.format([[obj:queueGameEngineLua("rawset(_G, 'simpleTuneTestAnswer', " .. serialize((function() %s end)()) .. ")")]], code))
  return t.wait("the other car's answer", function() return rawget(_G, "simpleTuneTestAnswer") end, 10)
end

-- A tuned car that the player has got out of, into another one. Returns the two vehicles.
local function leaveTunedCar(t)
  core_vehicles.removeAllExceptCurrent()
  t.spawn("covet", "turbo")
  changeAll()
  t.sleep(3)
  t.car([[rawset(_G, "simpleTuneTestTune", require("simpleTune/upvalues").find(simpleTuneVlua.applyTune, "applied").tune)]])
  local first = getPlayerVehicle(0)
  local second = core_vehicles.spawnNewVehicle("etk800", {config = "vehicles/etk800/844_250_A.pc", autoEnterVehicle = false,
    pos = first:getPosition() + vec3(8, 0, 0)})
  t.sleep(2)
  t.rebuild("getting in", function() be:enterVehicle(0, second) end)
  return first, second
end

-- The commands a rebuilt car would get, without a car: all within one frame.
local function recordReplay(vehicleId)
  local commands, original = {}, getObjectByID
  local standIn = {queueLuaCommand = function(_, command) table.insert(commands, command) end}
  rawset(_G, "getObjectByID", function(id) return id == vehicleId and standIn or original(id) end)
  local ok, err = pcall(function()
    simpleTune_bridge.onVehicleSpawned(vehicleId)
    simpleTune_bridge.onUpdate()
  end)
  rawset(_G, "getObjectByID", original)
  if not ok then error(err, 0) end
  return commands
end

return {
  {name = "Rebuild: the player's car gets every kind of settings back", run = function(t)
    t.spawn("covet", "turbo")
    changeAll()
    t.sleep(1)
    checkAll(t, "before", t.car(readApplied))
    t.rebuild("the car", function() core_vehicle_manager.reloadVehicle(0) end)
    t.sleep(1)
    checkAll(t, "after", t.car(readApplied))
  end},
  {name = "Rebuild: a car the player is not in gets them too", run = function(t)
    local first = leaveTunedCar(t)
    local id = first:getID()
    checkAll(t, "before", ask(t, first, readApplied))
    t.check("leaving it sends it nothing", ask(t, first, [[
      return require("simpleTune/upvalues").find(simpleTuneVlua.applyTune, "applied").tune == rawget(_G, "simpleTuneTestTune")]]))
    t.rebuild("all cars", function() core_vehicle_manager.reloadAllVehicles() end)
    t.sleep(2)
    checkAll(t, "after", ask(t, first, readApplied))
    local commands = recordReplay(id)
    t.equal("one command to load the mod and one for each kind", #commands, 5)
    for i, name in ipairs({"extensions.load", "applyTune", "applyTires", "applyChassis", "applyBody"}) do
      t.check("in the same order every time: " .. name, commands[i] and commands[i]:find(name, 1, true), commands[i])
    end
    t.equal("settings that reach no car", simpleTune_bridge.applyBody({weight = 1.1}, 999999), false)
    t.equal("are not kept for one", #recordReplay(999999), 0)
  end},
  {name = "Rebuild: a car the player leaves before it has reported itself gets them too", run = function(t)
    local first, second = leaveTunedCar(t)
    t.rebuild("back in the first", function() be:enterVehicle(0, first) end)
    t.rebuild("a rebuild and out of it at once", function()
      core_vehicle_manager.reloadVehicle(0)
      be:enterVehicle(0, second)
    end)
    t.sleep(2)
    checkAll(t, "after", ask(t, first, readApplied))
  end},
  {name = "Rebuild: a car left right after a swap doesn't get what was made for its old engine", run = function(t)
    local first, second = leaveTunedCar(t)
    t.loadCatalog()
    t.rebuild("back in the first", function() be:enterVehicle(0, first) end)
    t.sleep(1)
    t.rebuild("a swap and out of it at once", function()
      simpleTune_swapper.swap(first:getID(), t.pickEngine())
      t.wait("the rebuild", function() return not t.state().info end) -- it puts the player back into the car
      be:enterVehicle(0, second)
    end)
    t.sleep(2)
    local applied = ask(t, first, readApplied)
    t.check("nothing is sent back", applied.tune == nil and applied.body == nil, jsonEncode(applied))
    t.rebuild("back in it", function() be:enterVehicle(0, first) end)
    t.sleep(1)
    checkAll(t, "with the player in it", t.car(readApplied))
  end},
  {name = "Rebuild: the physics of a car the player is not in blow up", run = function(t)
    local first, second = leaveTunedCar(t)
    simpleTune_bodyTuner.change({weight = 1.1})
    t.sleep(3)
    local heavy, own = ask(t, first, getMass), t.car(getMass)
    simpleTune_physicsGuard.onInstabilityDetected(-1)
    t.near("a car that is not known changes nothing", simpleTune_bodyTuner.getSettings().weight, 1.1)
    t.expectLog("became unstable")
    simpleTune_physicsGuard.onInstabilityDetected(first:getID())
    t.sleep(1)
    t.equal("its weight goes back to stock", ask(t, first, readApplied).body.weight, 1)
    t.check("so it gets lighter", ask(t, first, getMass) < heavy * 0.95, ask(t, first, getMass))
    t.near("the player's car keeps its weight", t.car(getMass), own, 0.002)
    t.near("and its setting", simpleTune_bodyTuner.getSettings().weight, 1.1)
    t.rebuild("all cars", function() core_vehicle_manager.reloadAllVehicles() end)
    t.sleep(2)
    t.equal("a rebuild doesn't bring the weight back", ask(t, first, readApplied).body.weight, 1)
    t.near("but the rest", ask(t, first, readApplied).tune.power, 1.4)
    t.rebuild("back in the first", function() be:enterVehicle(0, first) end)
    t.near("its slider is at stock", simpleTune_bodyTuner.getSettings().weight or 1, 1)
    second:delete()
    t.sleep(1)
  end},
  {name = "Rebuild: the car leaves out what no car can take", run = function(t)
    t.spawn("covet", "turbo")
    t.sleep(2)
    local own = t.car(getMass)
    t.expectLog("Left at stock, as no car can take these settings")
    t.car([[
      simpleTuneVlua.applyBody({weight = 0/0, balance = -5, downforceFront = 1e9, drag = -1})
      simpleTuneVlua.applyChassis({stiffnessFront = 0, stiffnessRear = -1, dampingFront = 1/0, heightRear = 40, brakeForce = "x", brakeBias = 7})
      simpleTuneVlua.applyTires({gripFront = -1, gripRear = 1e6, pressureFront = 0, pressureRear = 5000})]])
    t.sleep(3)
    t.near("the car keeps its weight", t.car(getMass), own, 0.002)
    t.check("and stands still", t.car("return obj:getVelocity():length()") < 1)
    t.check("on its wheels", t.car("return obj:getDirectionVectorUp().z") > 0.9)
    local clean = t.car([[
      return require("simpleTune/settingLimits").clean({stiffnessFront = 1.5, stiffnessRear = 0, brakeBias = 0.6, other = 1, drag = 0/0},
        {stiffness = {0.1, 10}, brakeBias = {0, 1}, drag = {0, 20}})]])
    t.equal("a good value stays", clean.stiffnessFront, 1.5)
    t.equal("also one with limits of its own", clean.brakeBias, 0.6)
    t.check("the others go", clean.stiffnessRear == nil and clean.other == nil and clean.drag == nil, jsonEncode(clean))
    -- The widest a slider goes has to get through.
    for name, tuner in pairs({applyBody = simpleTune_bodyTuner, applyChassis = simpleTune_chassisTuner, applyTires = simpleTune_tireTuner}) do
      for _, side in ipairs({"min", "max"}) do
        local settings = {}
        for setting, range in pairs(tuner.getRanges()) do settings[setting] = range[side] end
        local kept = t.car(string.format([[
          local upvalues, limits = require("simpleTune/upvalues"), {}
          for _, module in ipairs({"suspension", "brakes", "weight", "aero"}) do tableMerge(limits, require("simpleTune/" .. module).limits) end
          tableMerge(limits, upvalues.find(require("simpleTune/tires").init, "limits"))
          return require("simpleTune/settingLimits").clean(%s, limits)]], serialize(settings)))
        for setting, value in pairs(settings) do t.near(name .. " takes the " .. side .. " of " .. setting, kept[setting], value, 0.001) end
      end
    end
  end},
  {name = "Rebuild: the turbo is read once", run = function(t)
    t.spawn("covet", "turbo")
    local stockPower, highest = t.state().result.power, simpleTune_tuner.getRanges().turboPSI.max
    local tuned = t.tune({turboPSI = highest}).power
    t.check("more boost gives more power", tuned > stockPower * 1.02, tuned)
    local ranges = t.car([[
      local boost, engine = require("simpleTune/boost"), powertrain.getDevice("mainEngine")
      local before = boost.getRanges().turbo
      boost.init(engine, nop) boost.init(engine, nop)
      return {before, boost.getRanges().turbo}]])
    t.equal("another start doesn't take the tuned boost for stock", ranges[2].stock, ranges[1].stock)
    t.near("the boost works as before", t.tune({power = 1.01}).power, tuned * 1.01, 0.005)
    t.tune({exhaust = "straight", boostGear1 = 0.5})
    local first = t.car(readTurbo)
    t.car([[
      local engine = powertrain.getDevice("mainEngine")
      for _, name in ipairs({"gearBoost", "exhaustTurbo"}) do require("simpleTune/" .. name).init(engine) end]])
    t.tune({power = 1.02})
    local second = t.car(readTurbo)
    t.check("a gear has less boost", first.start < first.stockStart * 0.9, first.start)
    t.near("and still as much as before", second.start, first.start, 0.001)
    t.near("the straight pipe drives the turbine as before", second.drive, first.drive, 0.001)
    simpleTune_tuner.setAll({}) -- the button below leaves these two alone
    t.near("and goes back to stock", t.tune(nil).power, stockPower, 0.002)
    t.equal("without anything left of it", t.car('return require("simpleTune/turboBoost").getOffset()'), 0)
  end}
}
