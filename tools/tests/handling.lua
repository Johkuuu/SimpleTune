-- SimpleTune: the settings of one thing leave the others alone, whether the car itself or
-- another mod has changed them. The body weight after rebuilds and resets. About 4 minutes.

-- Counts how often the suspension module writes to dampers, sway bars and springs, until stopCounting.
-- Only its own functions see the stand-in for the game's vehicle object: the game's C++ code
-- crashes if the real one is replaced for everybody.
local startCounting = [==[
  local find, suspension = require("simpleTune/upvalues").find, require("simpleTune/suspension")
  local applyAxle = find(suspension.apply, "applyAxle")
  local counts, standIn = {dampers = 0, bars = 0, springs = 0}, {}
  function standIn:setBoundedBeamDamp(...) counts.dampers = counts.dampers + 1 obj:setBoundedBeamDamp(...) end
  function standIn:setTorsionbarSpringDamp(...) counts.bars = counts.bars + 1 obj:setTorsionbarSpringDamp(...) end
  function standIn:setBeamSpringDamp(...) counts.springs = counts.springs + 1 obj:setBeamSpringDamp(...) end
  function standIn:setBeamLength(...) obj:setBeamLength(...) end
  local env = setmetatable({obj = standIn}, {__index = _G})
  local changed = {find(applyAxle, "applySpring"), find(find(applyAxle, "applyDampers"), "applyDamper"), find(find(applyAxle, "applySwayBars"), "applySwayBar")}
  for _, func in ipairs(changed) do setfenv(func, env) end
  rawset(_G, "simpleTuneTestCounts", {counts = counts, changed = changed})]==] -- the game warns about globals made any other way
local stopCounting = [[
  local counting = simpleTuneTestCounts
  for _, func in ipairs(counting.changed) do setfenv(func, _G) end
  simpleTuneTestCounts = nil
  return counting.counts]]

local function countWrites(t, action)
  t.car(startCounting)
  local ok, err = pcall(action)
  t.sleep(3) -- the settings are applied a second time once the car has settled
  local counts = t.car(stopCounting)
  if not ok then error(err, 0) end
  return counts
end

local readPressure = [[
  local group = v.data.pressureGroups[v.data.wheels[0].pressureGroup]
  return (obj:getGroupPressure(group) - 101325) / 6894.757]]

-- As the driver does it from the cab.
local letAirOut = [[
  for _, wheel in pairs(v.data.wheels) do
    obj:setGroupPressure(v.data.pressureGroups[wheel.pressureGroup], 12 * 6894.757 + 101325)
  end]]

return {
  {name = "Handling: adaptive dampers and sway bars keep the drive mode's setting", run = function(t)
    t.spawn("etkc", "kc8x_ttsport_plus_DCT")
    t.sleep(3)
    local counts = countWrites(t, function() simpleTune_chassisTuner.change({brakeForce = 1.2}) end)
    t.equal("the brakes write to no damper", counts.dampers, 0)
    t.equal("and to no sway bar", counts.bars, 0)
    counts = countWrites(t, function() simpleTune_chassisTuner.change({dampingFront = 1.3}) end)
    t.check("the damping does", counts.dampers > 0)
    t.equal("but to no sway bar", counts.bars, 0)
    counts = countWrites(t, function() simpleTune_chassisTuner.change({antiRollFront = 1.2}) end)
    t.check("the sway bar setting does", counts.bars > 0)
    counts = countWrites(t, function() t.car('controller.getController("driveModes").nextDriveMode()') end)
    t.check("another drive mode gets the damping", counts.dampers > 0)
    t.check("and the sway bars", counts.bars > 0)
    t.equal("but leaves springs alone, a crash can have bent them", counts.springs, 0)
    counts = countWrites(t, function() simpleTune_chassisTuner.change({dampingFront = 1, antiRollFront = 1}) end)
    t.check("going back to stock does as well", counts.dampers > 0)
    counts = countWrites(t, function() t.car("obj:requestReset(RESET_PHYSICS)") end)
    t.equal("after that a reset leaves the dampers to the drive mode again", counts.dampers, 0)
  end},
  {name = "Handling: grip leaves the tire pressure alone", run = function(t)
    t.spawn("starlander", "limo_base")
    t.sleep(2)
    local stock = t.car(readPressure)
    t.car(letAirOut)
    t.sleep(1)
    local low = t.car(readPressure)
    t.note(string.format("stock %.1f PSI, let down to %.1f PSI", stock, low))
    simpleTune_tireTuner.change({gripFront = 1.2, gripRear = 1.2})
    t.sleep(1.5)
    t.near("after the grip was changed", t.car(readPressure), low, 0.1)
    simpleTune_tireTuner.change({pressureFront = 40, pressureRear = 40})
    t.sleep(1.5)
    t.check("the pressure setting still works", t.car(readPressure) > stock * 1.1, t.car(readPressure))
    simpleTune_tireTuner.reset()
    t.sleep(1.5)
    t.near("and goes back to stock", t.car(readPressure), stock, 0.1)
    t.car(letAirOut)
    t.sleep(1)
    simpleTune_tireTuner.change({gripFront = 1.1, gripRear = 1.1})
    t.sleep(1.5)
    t.near("after that the grip leaves it alone again", t.car(readPressure), low, 0.1)
  end},
  {name = "Handling: a setting that failed is tried again after a reset", run = function(t)
    t.spawn("covet", "15zxi_M")
    local getMass = "local mass = 0 for _, node in pairs(v.data.nodes) do mass = mass + obj:getNodeMass(node.cid) end return mass"
    local own = t.car(getMass)
    simpleTune_bodyTuner.change({weight = 1.2})
    t.sleep(2.5)
    local heavy = t.car(getMass)
    t.check("the weight setting works", heavy > own * 1.05, heavy)
    simpleTune_bodyTuner.reset()
    t.sleep(2.5)
    t.expectLog("Module 'weight' failed in apply")
    t.car([[local weight = require("simpleTune/weight") weight.real = weight.apply weight.apply = function() error("made to fail by a test") end]])
    simpleTune_bodyTuner.change({weight = 1.2})
    t.sleep(2.5)
    t.near("it failed", t.car(getMass), own, 0.01)
    t.car([[local weight = require("simpleTune/weight") weight.apply = weight.real obj:requestReset(RESET_PHYSICS)]])
    t.sleep(4)
    t.near("the reset brings it", t.car(getMass), heavy, 0.01)
    simpleTune_bodyTuner.reset()
  end},
  {name = "Handling: the weight setting survives a rebuild", run = function(t)
    local getMass = "local mass = 0 for _, node in pairs(v.data.nodes) do mass = mass + obj:getNodeMass(node.cid) end return mass"
    for _, car in ipairs({{"etk800", "844_250_A"}, {"covet", "15zxi_M"}, {"us_semi", "tc83_longhaul"}}) do
      local model = car[1]
      t.spawn(model, car[2])
      t.sleep(3)
      local own = t.car(getMass)
      simpleTune_bodyTuner.change({weight = 1.3})
      t.sleep(2.5)
      local heavy = t.car(getMass)
      t.check(model .. ": the car gets heavier", heavy > own * 1.05, heavy)
      for try = 1, 3 do -- the time a rebuild takes differs from one to the next
        t.rebuild(model, function()
          core_vehicle_partmgmt.setConfig(core_vehicle_manager.getVehicleData(t.state().vehicleId).config)
        end)
        t.sleep(3)
        t.near(string.format("%s: as heavy after rebuild %d", model, try), t.car(getMass), heavy, 0.01)
      end
      simpleTune_bodyTuner.reset()
      t.sleep(0.5)
    end
  end},
  {name = "Handling: the weight is right when it is set at the moment of a reset", run = function(t)
    local getMass = "local mass = 0 for _, node in pairs(v.data.nodes) do mass = mass + obj:getNodeMass(node.cid) end return mass"
    local function rebuild() core_vehicle_manager.reloadVehicle(0) end
    local function reset() be:resetVehicle(0) end
    local function whilePaused(action)
      simTimeAuthority.pause(true)
      t.sleep(0.5)
      local ok, err = pcall(action)
      t.sleep(2)
      simTimeAuthority.pause(false)
      if not ok then error(err, 0) end
    end
    for _, case in ipairs({
      {"a reset", reset}, {"another reset", reset},
      {"a reset while paused", function() whilePaused(reset) end},
      {"a reset and then the weight while paused", function() whilePaused(function()
        simpleTune_bodyTuner.reset()
        t.sleep(0.3)
        reset()
        t.sleep(0.3)
        simpleTune_bodyTuner.change({weight = 1.3})
      end) end},
      {"a rebuild while paused", function() whilePaused(rebuild) end}
    }) do
      t.spawn("etk800", "844_250_A")
      t.sleep(3)
      local own = t.car(getMass)
      simpleTune_bodyTuner.change({weight = 1.3})
      t.sleep(2.5)
      local heavy = t.car(getMass)
      t.car('require("simpleTune/weight").init()') -- as if the car had just been built and had no weight yet
      t.sleep(1.5)
      case[2]()
      t.sleep(4)
      t.near(case[1] .. ": as heavy as without it", t.car(getMass), heavy, 0.002)
      simpleTune_bodyTuner.reset()
      t.sleep(2)
      t.near(case[1] .. ": back at its own weight", t.car(getMass), own, 0.002)
    end
  end},
  {name = "Handling: the loud turbo gets along with a mod that wraps it", run = function(t)
    t.spawn("covet", "turbo")
    t.tune({exhaust = "straight"})
    t.car([[
      local turbo = powertrain.getDevice("mainEngine").turbocharger
      local before = turbo.updateSounds
      rawset(_G, "simpleTuneTestCalls", 0)
      turbo.updateSounds = function(...) simpleTuneTestCalls = simpleTuneTestCalls + 1 before(...) end]])
    t.tune({exhaust = "straight", power = 1.2})
    t.sleep(0.5)
    local first = t.car("return simpleTuneTestCalls")
    t.sleep(0.5)
    local calls = t.car("return simpleTuneTestCalls") - first
    t.check("it is called once per frame", calls > 0 and calls < 2000, calls)
    t.tune(nil)
  end}
}
