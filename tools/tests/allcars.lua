-- SimpleTune: every vehicle of the game and of the player's mods, one test each, about a minute per car.
-- Uses every slider, switch and stock button of every page with the mouse, drives with everything at its
-- limits, swaps engine, gearbox and kits, saves the build, shares it as a code and loads it again, and
-- checks each time that the car is what it was before. Run one with "allcars:etk800".

local robot = simpleTuneTest.include("carRobot.lua")

local sliderPages = {"quickTune", "launch", "drivetrain", "tires", "suspension", "steering", "body"}
local tuners = {"simpleTune_tuner", "simpleTune_tireTuner", "simpleTune_chassisTuner", "simpleTune_bodyTuner"}

-- name: "min" or "max". Every slider setting at its limit, at once.
local function setAllTo(name)
  for _, tunerName in ipairs(tuners) do
    local tuner, settings = extensions[tunerName], {}
    for key, range in pairs(tuner.getRanges() or {}) do settings[key] = range[name] end
    if tuner.getSettings() then tuner.setAll(settings) end
  end
end

local function checkAlive(t, what)
  local speed = t.car("return obj:getVelocity():length()")
  t.check(what .. ": the car is still in one piece", type(speed) == "number" and speed == speed and speed < 400, speed)
end

local function getOutput(t)
  local result = t.state().result
  return result and {power = result.power, torque = result.torque, maxRPM = result.maxRPM}
end

-- The game's own damage: a heavy body with three times the power hurts the engine in some trucks,
-- and a hurt engine makes a little less power until the next reset.
local function isEngineHurt(t)
  return t.car([[local engine = powertrain.getDevice("mainEngine") return engine ~= nil and (engine.damageFrictionCoef or 1) > 1]])
end

local function openPages(t)
  for _, page in ipairs(robot.pages) do
    t.tab(page)
    robot.scrollThrough(t)
  end
end

local function useSliders(t, stock)
  for _, page in ipairs(sliderPages) do
    t.tab(page)
    local count = robot.dragSliders(t, page, 1)
    if count > 0 then
      t.car("return 1")
      robot.dragSliders(t, page, 0)
      robot.dragSliders(t, page, 0.3)
      if page ~= "steering" then robot.clickSwitches(t) end
      robot.clickStockButtons(t)
    end
  end
  robot.settle(t)
  t.sleep(2.2) -- the chassis settings are applied a second time once the car has settled
  robot.compareCars(t, "the sliders' stock buttons bring the car back", stock, robot.readCar(t))
end

local function driveAtLimits(t, hasEngine)
  for _, limit in ipairs({"max", "min"}) do
    setAllTo(limit)
    t.sleep(0.5)
    local output, wasHurt = getOutput(t), isEngineHurt(t)
    if hasEngine then
      t.check("the output at " .. limit, output == nil or not robot.findBadNumber(output, "output"), output and jsonEncode(output))
      t.drive(3)
    end
    checkAlive(t, "everything at " .. limit)
    be:resetVehicle(0)
    t.sleep(2.5)
    checkAlive(t, "everything at " .. limit .. ", after a reset")
    if wasHurt then t.note("the engine was hurt at " .. limit .. ", its output is not compared") end
    if output and t.state().result and not wasHurt then t.near("the same output after a reset", t.state().result.power, output.power, 0.01) end
  end
  robot.resetSliders()
  be:resetVehicle(0)
  t.sleep(2.5)
end

local function pickVisible(random, entries)
  local list = {}
  for _, entry in ipairs(entries) do
    if not entry.isDuplicate then table.insert(list, entry) end
  end
  return list[random(1, #list)]
end

local function swapAndShare(t, random, model)
  local vehicleId, ownConfig = t.state().vehicleId, robot.readConfig(t)
  local ownPower = t.state().result.power
  local engine, gearbox = pickVisible(random, simpleTune_catalog.getEngines()), pickVisible(random, simpleTune_catalog.getGearboxes())
  local driveline = t.state().info.stock.driveline
  local hasGearbox = not driveline or driveline.hasGearbox -- the car crusher's engine only drives a pump
  t.note("engine " .. engine.id .. ", gearbox " .. (hasGearbox and gearbox.id or "none, as the vehicle has none"))
  local info = t.rebuild("the engine", function() simpleTune_swapper.swap(vehicleId, engine) end)
  t.check("the engine is in: " .. engine.id, info.swap and info.swap.applied)
  if hasGearbox then
    info = t.rebuild("the gearbox", function() simpleTune_swapper.swapGearbox(vehicleId, gearbox) end)
    t.check("the gearbox is in: " .. gearbox.id, info.gearboxSwap and info.gearboxSwap.applied)
  end

  local slots = simpleTune_boostKits.addTo(simpleTune_parts.getSlots() or {})
  for _, slot in ipairs(slots) do
    if simpleTune_boostKits.isKitRow(slot) and #slot.options > 1 then
      local option = slot.options[random(2, #slot.options)]
      t.note(slot.kind .. " " .. option.part)
      t.rebuild("the kit", function() simpleTune_boostKits.pick(slot, option) end)
      local kit = simpleTune_swapper.getKits(vehicleId)[slot.kind]
      t.check("the kit is in: " .. option.part, kit and kit.applied)
    end
  end
  openPages(t)
  simpleTune_tuner.change({power = 1.4, launch = true, gearing = 0.9})
  simpleTune_tireTuner.change({gripFront = 1.3, gripRear = 1.2})
  simpleTune_bodyTuner.change({weight = 0.9})
  t.sleep(0.5)
  local output = getOutput(t)
  t.drive(3)
  checkAlive(t, "with the swaps")

  -- The build, as a player saves, shares and loads it.
  local build = simpleTune_builds.getCurrent()
  if t.check("the build can be read", build) then
    local name = "Test 100% " .. model
    t.check("the build is saved", simpleTune_setups.save(name, t.state().info.displayName, simpleTune_tuner.getSettings(), build))
    local code = require("simpleTune/share/buildCode").fromSetup({name = name, engine = t.state().info.displayName, settings = simpleTune_tuner.getSettings(), build = build})
    local setup, problem = require("simpleTune/share/buildCode").toSetup(code)
    if t.check("the code can be read", setup, problem) then
      local swapped = robot.readConfig(t)
      robot.resetSliders()
      t.rebuild("the own engine", function() simpleTune_swapper.restore(vehicleId) end)
      if hasGearbox then t.rebuild("the own gearbox", function() simpleTune_swapper.restoreGearbox(vehicleId) end) end
      t.rebuild("the build from the code", function() t.note(simpleTune_builds.load(setup.build, setup.settings) or "loaded without a message") end)
      robot.settle(t, 1)
      robot.compareConfigs(t, "the build from the code has the same parts", swapped, robot.readConfig(t))
      if output then t.near("the build from the code has the same power", t.state().result.power, output.power, 0.01) end
    end
    for _, saved in ipairs(simpleTune_setups.getAll()) do
      if saved.name == name then simpleTune_setups.remove(saved) break end
    end
  end

  -- And everything back.
  robot.resetSliders()
  t.rebuild("the own engine", function() simpleTune_swapper.restore(vehicleId) end)
  if hasGearbox then t.rebuild("the own gearbox", function() simpleTune_swapper.restoreGearbox(vehicleId) end) end
  if simpleTune_parts.hasChanges() then t.rebuild("the own parts", function() simpleTune_parts.restoreOriginals() end) end
  robot.settle(t)
  robot.compareConfigs(t, "the car has its own parts again", ownConfig, robot.readConfig(t))
  t.near("the car has its own power again", t.state().result.power, ownPower, 0.005)
end

local function testCar(t, model, config)
  local random = robot.newRandom(robot.seedOf(model))
  local info = t.spawn(model, config)
  t.sleep(1)
  local isCombustion = info.stock ~= nil and info.deviceType == "combustionEngine"
  t.note(string.format("%s, engine: %s (%s)", config, tostring(info.displayName), tostring(info.deviceType)))
  t.check("the report has no bad number", not robot.findBadNumber(info, "info"), robot.findBadNumber(info, "info"))
  local stock = robot.readCar(t)
  openPages(t)
  robot.compareCars(t, "looking at the pages changes nothing", stock, robot.readCar(t))
  useSliders(t, stock)
  driveAtLimits(t, info.hasEngine)
  if isCombustion then
    t.spawn(model, config)
    t.sleep(1)
    stock = robot.readCar(t)
    swapAndShare(t, random, model)
    robot.compareCars(t, "the car is stock again after the swaps", stock, robot.readCar(t))
  end
  t.closeWindow()
end

local tests = {{name = "The parts index", run = function(t) t.loadCatalog() end}}
for _, model in ipairs(robot.getModels()) do
  table.insert(tests, {name = model.type .. ": " .. model.key, run = function(t) testCar(t, model.key, model.config) end})
end
return tests
