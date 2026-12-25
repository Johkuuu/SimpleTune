-- SimpleTune: everything at the wrong moment: swaps without waiting, several cars at once, the car
-- taken away, the game paused, reset over and over. Also how long the window takes to draw and
-- whether it leaves anything behind in memory. About 4 minutes.

local robot = simpleTuneTest.include("carRobot.lua")

local readTuned = [[
  local tuning = rawget(_G, "simpleTuneVlua")
  return tuning ~= nil and powertrain.getDevice("mainEngine").torqueData.maxTorque or -1]]

-- Asks any car, not only the player's. Returns what the car's own Lua answers.
local function ask(t, vehicle, code)
  rawset(_G, "simpleTuneTestAnswer", nil)
  vehicle:queueLuaCommand(string.format([[obj:queueGameEngineLua("rawset(_G, 'simpleTuneTestAnswer', " .. serialize((function() %s end)()) .. ")")]], code))
  return t.wait("the other car's answer", function() return rawget(_G, "simpleTuneTestAnswer") end, 10)
end

local function spawnBeside(model, config)
  local pos = getPlayerVehicle(0):getPosition() + vec3(8, 0, 0)
  return core_vehicles.spawnNewVehicle(model, {config = "vehicles/" .. model .. "/" .. config .. ".pc", autoEnterVehicle = false, pos = pos})
end

local function enter(t, vehicle)
  return t.rebuild("getting in", function() be:enterVehicle(0, vehicle) end)
end

local function getPower() return simpleTune_tuner.getSettings().power end

return {
  {name = "Chaos: swaps without waiting for the car", run = function(t)
    t.loadCatalog()
    t.spawn("covet", "turbo")
    t.expectLog("could not be fitted") t.expectLog("did not come back in time")
    local random, vehicleId = robot.newRandom(7), t.state().vehicleId
    local engines, gearboxes, last, lastBox = simpleTune_catalog.getEngines(), simpleTune_catalog.getGearboxes(), nil, nil
    t.tab("engine")
    for i = 1, 14 do
      last = engines[random(1, #engines)]
      simpleTune_swapper.swap(vehicleId, last)
      if i % 3 == 0 then lastBox = gearboxes[random(1, #gearboxes)] simpleTune_swapper.swapGearbox(vehicleId, lastBox) end
      if i % 4 == 0 then simpleTune_tuner.change({power = 1 + random()}) end
      if i % 5 == 0 then core_vehicle_manager.reloadVehicle(0) end
      t.frames(random(0, 2))
    end
    local info = robot.settle(t, 2)
    t.equal("the last engine is in", info.swap and info.swap.applied and info.swap.id, last.id)
    t.equal("the last gearbox is in", info.gearboxSwap and info.gearboxSwap.applied and info.gearboxSwap.id, lastBox.id)
    t.check("the car answers", t.car("return 1") == 1)
    simpleTune_swapper.restore(vehicleId)
    simpleTune_swapper.restoreGearbox(vehicleId)
    simpleTune_swapper.restore(vehicleId)
    info = robot.settle(t, 1.5)
    t.check("nothing is left of it", info.swap == nil and info.gearboxSwap == nil)
  end},
  {name = "Chaos: picking the same car again gives a stock one", run = function(t)
    t.spawn("covet", "turbo")
    t.sleep(1)
    local stock, stockPower = robot.readCar(t), t.state().result.power
    t.tune({power = 1.8, gearing = 1.3})
    simpleTune_chassisTuner.change({heightFront = 0.05})
    simpleTune_bodyTuner.change({weight = 1.3})
    t.sleep(0.5)
    t.spawn("covet", "turbo")
    t.sleep(2.5)
    t.check("no tune is left", (getPower() or 1) == 1 and not simpleTune_tuner.getSettings().gearing and not simpleTune_bodyTuner.getSettings().weight and not simpleTune_chassisTuner.getSettings().heightFront)
    robot.compareCars(t, "nor in the car", stock, robot.readCar(t))
    t.tune({power = 1.5})
    t.rebuild("the car reloaded", function() core_vehicle_manager.reloadVehicle(0) end)
    t.near("a reload keeps the tune", getPower(), 1.5)
    -- What the game's livery editor does.
    simpleTune_bodyTuner.change({weight = 1.2})
    t.rebuild("the same car put back", function() core_vehicles.replaceVehicle("covet", {config = core_vehicle_manager.getVehicleData(t.state().vehicleId).config}) end)
    t.sleep(1)
    t.near("being painted keeps the tune", getPower(), 1.5)
    t.near("and the weight", simpleTune_bodyTuner.getSettings().weight, 1.2)
    t.near("also in the car", t.state().result.power, stockPower * 1.5, 0.01)
  end},
  {name = "Chaos: several cars keep their own tune", run = function(t)
    core_vehicles.removeAllExceptCurrent()
    t.spawn("covet", "turbo")
    t.tune({power = 2})
    local first, tuned = getPlayerVehicle(0), t.car(readTuned)
    local second = spawnBeside("etk800", "844_250_A")
    t.sleep(2)
    enter(t, second)
    t.check("the second car is stock", (getPower() or 1) == 1)
    t.tune({power = 1.3})
    t.near("the first keeps its power", ask(t, first, readTuned), tuned)
    for i = 1, 12 do
      be:enterVehicle(0, i % 2 == 0 and first or second)
      if i % 3 == 0 then simpleTune_tuner.change({gearing = 1.1}) end -- while no car may have reported yet
      t.frames(i % 4)
    end
    robot.settle(t, 1)
    t.near("back in the first", getPower(), 2)
    enter(t, second)
    t.near("back in the second", getPower(), 1.3)
    t.rebuild("all cars reloaded", function() core_vehicle_manager.reloadAllVehicles() end)
    t.sleep(2)
    t.near("the second is tuned", getPower(), 1.3)
    t.near("the first has got its tune back by itself", ask(t, first, readTuned), tuned)
    first:delete()
    t.sleep(1)
    for _, page in ipairs(robot.pages) do t.tab(page) end
    t.near("the second does not mind that the first is gone", getPower(), 1.3)
  end},
  {name = "Chaos: the physics blow up", run = function(t)
    t.spawn("covet", "turbo")
    t.sleep(2)
    local vehicleId, stock = t.state().vehicleId, robot.readCar(t)
    t.expectLog("became unstable")
    simpleTune_bodyTuner.change({weight = 1.1, balance = 0.01})
    t.sleep(0.5)
    t.car([[for _, node in pairs(v.data.nodes) do if not node.wheelID then obj:setNodeMass(node.cid, node.nodeWeight * 0.05) end end]])
    t.wait("trouble", function() return (simpleTune_bodyTuner.getSettings().weight or 1) == 1 end, 10)
    t.sleep(4)
    local count = t.takeUnstable()
    if not getPlayerVehicle(0) then
      -- The game puts the car back where it is by then. If that is far out in space, it blows up again.
      t.check("the game removed the car only after a second time", count == 2, count)
      t.note("the car was thrown too far away, so the game has removed it")
      return
    end
    t.check("the physics did blow up, but only once", count == 1, count)
    t.check("the game has kept the car", t.state().vehicleId == vehicleId and getPlayerVehicle(0) ~= nil)
    t.equal("the balance is back too", simpleTune_bodyTuner.getSettings().balance or 0, 0)
    robot.compareCars(t, "the car is stock again", stock, robot.readCar(t))
  end},
  {name = "Chaos: the car goes away", run = function(t)
    t.loadCatalog()
    core_vehicles.removeAllExceptCurrent()
    t.spawn("covet", "turbo")
    t.tune({power = 1.5})
    -- Never remove a car that is still being rebuilt: the graphics card once stopped with a memory
    -- fault at that moment, which the game did not survive.
    t.rebuild("the swap", function() simpleTune_swapper.swap(t.state().vehicleId, t.pickEngine()) end)
    t.sleep(1)
    core_vehicles.removeCurrent()
    t.sleep(1)
    t.check("no car", not getPlayerVehicle(0))
    for _, page in ipairs(robot.pages) do
      t.tab(page)
      robot.scrollThrough(t)
    end
    t.shot("chaos no car")
    for _, tuner in ipairs({simpleTune_tuner, simpleTune_tireTuner, simpleTune_chassisTuner, simpleTune_bodyTuner}) do
      t.check("settings without a car", pcall(tuner.setAll, {power = 2, weight = 2}))
      t.check("ranges without a car", pcall(tuner.getRanges))
    end
    t.check("no build without a car", pcall(simpleTune_builds.getCurrent))
    core_vehicles.spawnNewVehicle("covet", {config = "vehicles/covet/15zxi_M.pc"})
    robot.settle(t, 1.5)
    t.check("a new car is stock", (getPower() or 1) == 1 and t.state().info.swap == nil)
  end},
  {name = "Chaos: on foot", run = function(t)
    t.spawn("covet", "15zxi_M")
    t.tune({power = 1.4})
    local vehicleId = t.state().vehicleId
    -- The game says no while the car still rolls a little.
    t.wait("out of the car", function() return gameplay_walk.setWalkingMode(true) end)
    t.sleep(2)
    t.check("a walking player has no car to tune", t.state().vehicleId == nil)
    for _, page in ipairs(robot.pages) do t.tab(page) end
    t.shot("chaos on foot")
    gameplay_walk.setWalkingMode(false)
    t.sleep(2)
    if getPlayerVehicle(0) and getPlayerVehicle(0).JBeam ~= "covet" then be:enterVehicle(0, getObjectByID(vehicleId)) end
    robot.settle(t, 1)
    t.near("the car still has its tune", getPower(), 1.4)
  end},
  {name = "Chaos: resets and pause", run = function(t)
    t.spawn("etk800", "844_250_A")
    t.sleep(2.5)
    local stock, random = robot.readCar(t), robot.newRandom(3)
    simpleTune_tuner.change({power = 2.5, gearing = 1.4, launch = true, exhaust = "straight"})
    simpleTune_chassisTuner.change({heightFront = 0.04, stiffnessRear = 1.6, brakeForce = 1.5})
    simpleTune_bodyTuner.change({weight = 1.4})
    t.sleep(6) -- enough for a rebuild, after which the weight comes last
    local tuned = robot.readCar(t)
    for _ = 1, 40 do
      be:resetVehicle(0)
      t.frames(random(0, 12))
    end
    t.sleep(3)
    robot.compareCars(t, "40 resets change nothing", tuned, robot.readCar(t))
    simTimeAuthority.pause(true)
    t.sleep(0.5)
    robot.resetSliders()
    t.tab("quickTune")
    t.sleep(1)
    simTimeAuthority.pause(false)
    t.sleep(6)
    robot.compareCars(t, "stock set while the game was paused", stock, robot.readCar(t))
    simTimeAuthority.setInstant(0.05)
    t.tune({power = 1.5})
    simTimeAuthority.setInstant(1)
    t.tune(nil)
  end},
  {name = "Chaos: the window is quick and leaves nothing behind", run = function(t)
    t.loadCatalog()
    t.spawn("etk800", "844_250_A")
    t.sleep(1)
    local draw = simpleTune_ui_mainWindow.onUpdate
    for _, page in ipairs(robot.pages) do
      t.tab(page)
      t.frames(20)
      collectgarbage() collectgarbage("stop")
      local before, clock = collectgarbage("count"), hptimer()
      for _ = 1, 20 do draw(0) end
      local time, garbage = clock:stop() / 20, (collectgarbage("count") - before) / 20
      collectgarbage("restart")
      t.note(string.format("%s: %.2f ms and %.1f KB per frame", page, time, garbage))
      t.check(page .. " draws quickly", time < 4, time)
      t.frames(1)
    end
    collectgarbage() collectgarbage()
    local before = collectgarbage("count")
    for _ = 1, 15 do
      for _, page in ipairs(robot.pages) do t.tab(page) end
      t.rebuild("a rebuild", function() core_vehicle_manager.reloadVehicle(0) end)
    end
    collectgarbage() collectgarbage()
    local grown = collectgarbage("count") - before
    t.note(string.format("memory after 15 rebuilds and all pages: %+.0f KB", grown))
    t.check("memory does not pile up", grown < 15000, grown)
  end}
}
