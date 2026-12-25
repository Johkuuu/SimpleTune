-- SimpleTune: the rules that fit an engine, a gearbox and a converter to a car, with numbers that no
-- part of the game has (yet). Works on made-up cars, so it takes no time.

local couplingMatch = require("simpleTune/swap/couplingMatch")
local engineCheck = require("simpleTune/swap/engineCheck")
local partReader = require("simpleTune/index/partReader")
local shiftMatch = require("simpleTune/swap/shiftMatch")
local weightMatch = require("simpleTune/swap/weightMatch")
local vehicleConfig = require("simpleTune/vehicleConfig")

-- 200 Nm are left once the friction is taken off.
local function newEngine(changes)
  return tableMerge({idleRPM = 800, maxRPM = 6000, friction = 15, torque = {{"rpm", "torque"}, {0, 0}, {1000, 215}, {6000, 215}}}, changes or {})
end

-- The revs a converter holds an engine with this torque at while the car stands still. From the
-- game's torqueConverter.lua, with the stiffness it takes if a converter says nothing.
local function getStall(diameter, torque)
  return math.sqrt(torque / (0.004 * 844 * 10 / 11 * diameter ^ 5)) * 30 / math.pi
end

local function matchConverter(diameter, torque)
  local converter = {converterDiameter = diameter}
  local vehicle = {mainEngine = newEngine(), gearbox = {}, torqueConverter = converter}
  local donor = {coupling = {name = "torqueConverter", type = "torqueConverter"}, gearbox = {type = "automaticGearbox"}, sections = {torqueConverter = converter}}
  couplingMatch.apply(vehicle, donor, {torque = torque, redline = 6000}, 0.1, false)
  return converter.converterDiameter
end

local function newController()
  return {lowShiftUpRPM = {2000, 2400}, lowShiftDownRPM = {1000, 1200}, transmissionGearChangeDelay = 0.35, wheelSlipUpThreshold = 7}
end

local function matchShifts(donorController, donorType)
  local vehicle = {mainEngine = newEngine(), gearbox = {gearRatios = {-3, 0, 3, 2, 1}}, vehicleController = newController()}
  local donor = {gearbox = {type = donorType}, sections = {vehicleController = donorController}}
  shiftMatch.apply(vehicle, donor, {torque = 200, redline = 6000}, true, "automaticGearbox")
  return vehicle.vehicleController
end

-- A trunk with twenty parts. In another order the game's Lua also goes through them in another one.
local function newTree(first, last, step)
  local children = {}
  for i = first, last, step do children["slot" .. i] = {path = "/slot" .. i .. "/", chosenPartName = i % 2 == 0 and "part" .. i or ""} end
  return {path = "/", chosenPartName = "car", children = children}
end

-- The build of a made-up car. changes: what is different in its config.
local function getBuildKey(changes)
  local config = tableMerge({partsTree = newTree(1, 20, 1), partConfigFilename = "vehicles/car/car.pc"}, changes)
  local original = core_vehicle_manager.getVehicleData
  rawset(core_vehicle_manager, "getVehicleData", function() return {config = config} end)
  local ok, key = pcall(vehicleConfig.getBuildKey, 1)
  rawset(core_vehicle_manager, "getVehicleData", original)
  if not ok then error(key, 0) end
  return key
end

local function getSwapKey(id, parts) return getBuildKey({simpleTune = {engine = {id = id, parts = parts}}}) end

local function newCar()
  return {
    options = {partOrigin = "car"}, powertrain = {{name = "mainEngine", partOrigin = "car_engine"}},
    nodes = {{cid = 1, partOrigin = "car_engine", nodeWeight = 60}, {cid = 2, partOrigin = "car_engine", nodeWeight = 40}, {cid = 3, partOrigin = "car", nodeWeight = 20}},
    beams = {}
  }
end

local function getCategory(slotType)
  local _, entry = partReader.read("part", {slotType = slotType, information = {name = "Part"}, mainEngine = {friction = 1}}, "car", "part.jbeam")
  return entry and entry.category
end

return {
  {name = "Rules: revs an engine can't run with", run = function(t)
    local function isFine(changes) return (pcall(engineCheck.apply, newEngine(changes), "covet")) end
    t.check("a good engine", isFine())
    t.check("a limiter above the highest revs, like the big trucks", isFine({revLimiterRPM = 7000}))
    t.check("a limiter that is switched off", isFine({hasRevLimiter = false, revLimiterRPM = 500}))
    t.check("not one that idles at its highest revs", not isFine({idleRPM = 6000}))
    t.check("nor above its limiter", not isFine({revLimiterRPM = 700}))
    t.check("nor with a limiter that is no number", not isFine({revLimiterRPM = "soon"}))
  end},
  {name = "Rules: an engine weighs what an engine can weigh", run = function(t)
    t.expectLog("which can't be right")
    for _, case in ipairs({{2505, 2505}, {36, 36}, {1e7, 5000}, {2, 10}}) do
      local car = newCar()
      local result = weightMatch.apply(car, case[1])
      t.equal(case[1] .. " kg: taken as", result and result.new, case[2])
      t.near("so weigh its nodes", car.nodes[1].nodeWeight + car.nodes[2].nodeWeight, case[2], 0.0001)
      t.equal("and the car keeps its own", car.nodes[3].nodeWeight, 20)
    end
  end},
  {name = "Rules: a converter for an engine with and without boost", run = function(t)
    local own = matchConverter(0.29, 200)
    t.near("one that fits stays", own, 0.29, 0.0001)
    local loose, looseBoosted = matchConverter(0.15, 200), matchConverter(0.15, 400)
    t.near("a loose one: no more than 55 % of the redline", getStall(loose, 200), 3300, 0.01)
    t.near("also with all of the boost", getStall(looseBoosted, 400), 3300, 0.01)
    local tight, tightBoosted = matchConverter(0.5, 200), matchConverter(0.5, 900)
    t.near("a tight one: the engine gets to 28 % of the redline", getStall(tight, 200), 1680, 0.01)
    t.near("before there is any boost", tightBoosted, tight, 0.0001)
    t.near("which goes before the highest revs", getStall(matchConverter(0.15, 2000), 200), 1680, 0.01)
  end},
  {name = "Rules: a gearbox that says nothing about shifting", run = function(t)
    local same = matchShifts({}, "automaticGearbox")
    t.equal("the same type: the car keeps its shift time", same.transmissionGearChangeDelay, 0.35)
    t.equal("one shift point for all gears", type(same.lowShiftUpRPM), "number")
    t.check("in good order", same.lowShiftDownRPM < same.lowShiftUpRPM, same.lowShiftDownRPM)
    local other = matchShifts({}, "manualGearbox")
    t.equal("another type: the shift time goes", other.transmissionGearChangeDelay, nil)
    t.check("but there are shift points", other.lowShiftUpRPM and other.lowShiftDownRPM)
    local some = matchShifts({lowShiftUpRPM = 3000}, "automaticGearbox")
    t.equal("one that says something is taken as it is", some.wheelSlipUpThreshold, nil)
  end},
  {name = "Rules: what is an ECU", run = function(t)
    for _, slotType in ipairs({"covet_engine_ecu", "petrol_ecuN52", "ecu", "engine_ecu_i4_2.0"}) do t.equal(slotType, getCategory(slotType), "ecu") end
    for _, slotType in ipairs({"covet_security", "executive_trim"}) do t.check(slotType .. " is none", getCategory(slotType) ~= "ecu", getCategory(slotType)) end
  end},
  {name = "Rules: what makes a car another build", run = function(t)
    local own, swapped = getBuildKey({}), getSwapKey("a/b")
    t.equal("a respawn doesn't", getBuildKey({partsTree = newTree(20, 1, -1)}), own)
    t.check("another part does", getBuildKey({partsTree = newTree(1, 19, 1)}) ~= own)
    t.check("a swap does", swapped ~= own)
    t.check("so does another engine", getSwapKey("a/c") ~= swapped)
    t.check("and a part inside the swapped one", getSwapKey("a/b", {["/turbo/"] = "big"}) ~= getSwapKey("a/b", {["/turbo/"] = "small"}))
    t.check("a broken config has a build too", type(getBuildKey({partsTree = {path = 5, children = {7, {children = "x"}}}, simpleTune = 3})) == "string")
  end},
  {name = "Rules: gearboxes without ratios are not taken for the same", run = function(t)
    t.loadCatalog()
    local count = 0
    for _, gearbox in ipairs(simpleTune_catalog.getGearboxes()) do
      if not gearbox.ratios then
        count = count + 1
        t.check(gearbox.id .. " is on the list", not gearbox.isDuplicate)
      end
    end
    t.note(count .. " without ratios")
  end}
}
