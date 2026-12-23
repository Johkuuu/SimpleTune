-- SimpleTune: engine swaps at the edge: engines that lack something, revs the car's gearbox can't
-- follow, two engines on one tank, and the way back when a swap has broken the car. About 3 minutes.

local donorResolver = require("simpleTune/swap/donorResolver")
local drivetrainMatch = require("simpleTune/swap/drivetrainMatch")
local engineCheck = require("simpleTune/swap/engineCheck")
local engineStats = require("simpleTune/swap/engineStats")
local shiftMatch = require("simpleTune/swap/shiftMatch")
local vehicleConfig = require("simpleTune/vehicleConfig")

local function curve(torque, maxRPM) return {{"rpm", "torque"}, {0, 0}, {1000, torque}, {maxRPM, torque}} end

local function newEngine(changes)
  return tableMerge({torque = curve(300, 6000), maxRPM = 6000, idleRPM = 800, friction = 15}, changes or {})
end

local function find(t, folder, part)
  return t.check("the engine " .. part, simpleTune_catalog.findEngine(folder, part)) or error("no engine " .. part, 0)
end

local function getUpvalue(func, name)
  for i = 1, 60 do
    local key, value = debug.getupvalue(func, i)
    if key == name then return value end
  end
end

-- The car's rev map, 0 without one, next to what its engine can do.
local readCVT = [[
  local gearbox, map, top = powertrain.getDevice("gearbox"), v.data.vehicleController.cvtTargetRPMMap, 0
  for row = 2, map and #map or 0 do for i = 2, #map[row] do top = math.max(top, tonumber(map[row][i]) or 0) end end
  return {top = top, ratio = gearbox.gearRatio, highest = gearbox.maxGearRatio, speed = electrics.values.wheelspeed, redline = powertrain.getDevice("mainEngine").maxRPM}]]

return {
  {name = "Swaps: an engine that lacks something is refused", run = function(t)
    local function isFine(changes, drop)
      local engine = newEngine(changes)
      if drop then engine[drop] = nil end
      return (pcall(engineCheck.apply, engine)), engine
    end
    t.check("a whole one is taken", isFine())
    for _, key in ipairs({"idleRPM", "maxRPM", "torque", "friction"}) do t.check("not without " .. key, not isFine(nil, key)) end
    t.check("not without revs", not isFine({maxRPM = 0}))
    t.check("not with endless revs", not isFine({maxRPM = math.huge}))
    t.check("not with a million revs", not isFine({maxRPM = 1e6}))
    t.check("not with a word as idle", not isFine({idleRPM = "$idle"}))
    t.check("not with a broken curve", not isFine({torque = {{"rpm", "torque"}, {0, 0}, {1000, "a lot"}}}))
    local isTaken, engine = isFine({torqueModIntake = {{"rpm", "torque"}, {0}}, thermalsLuaFileName = "powertrain/onlyInMyOwnCar", turbochargerLuaFileName = "powertrain/turbocharger"})
    t.check("small things are left out", isTaken and engine.torqueModIntake == nil and engine.thermalsLuaFileName == nil)
    t.equal("the game's own code stays", engine.turbochargerLuaFileName, "powertrain/turbocharger")
    isTaken, engine = isFine({torqueModIntake = {{"rpm", "torque"}, {0, 0}}, torqueModExhaust = {{"rpm", "torque"}, {0, 0}, {6000, -10}}})
    t.check("a curve needs two points", isTaken and engine.torqueModIntake == nil and engine.torqueModExhaust ~= nil)
  end},
  {name = "Swaps: code and data that only work in the engine's own car", run = function(t)
    local fileSystem, ownFile = FS, "/vehicles/testcar/lua/powertrain/ownTurbo.lua"
    local environment = setmetatable({FS = {fileExists = function(_, path) return path == ownFile or fileSystem:fileExists(path) end}}, {__index = _G})
    local hasCode = getUpvalue(getUpvalue(engineCheck.apply, "dropForeignCode"), "hasCode")
    setfenv(hasCode, environment)
    local own, foreign = newEngine({turbochargerLuaFileName = "powertrain/ownTurbo"}), newEngine({turbochargerLuaFileName = "powertrain/ownTurbo"})
    local ok, err = pcall(function() engineCheck.apply(own, "testcar") engineCheck.apply(foreign, "covet") end)
    setfenv(hasCode, _G)
    t.check("both are taken", ok, err)
    t.equal("its own car has the code", own.turbochargerLuaFileName, "powertrain/ownTurbo")
    t.equal("another one doesn't", foreign.turbochargerLuaFileName, nil)
    local strange, whole = {myMap = {1, 2}}, {engineDef = {}, pressurePSI = {}, inertia = 1}
    t.check("data for that code stays with it", engineCheck.isUsable(own, "turbocharger", strange))
    t.check("and is left out without it", not engineCheck.isUsable(foreign, "turbocharger", strange))
    t.check("a turbo for the game's code is taken", engineCheck.isUsable(foreign, "turbocharger", whole))
    t.check("not a supercharger of no kind", not engineCheck.isUsable(foreign, "supercharger", {pressurePSIPer1kRPM = 2}))
    t.check("sounds are not looked at", engineCheck.isUsable(foreign, "soundConfig", strange))
  end},
  {name = "Swaps: every engine in the list can be built", run = function(t)
    t.loadCatalog()
    local refused, count = {}, 0
    for _, engine in ipairs(simpleTune_catalog.getEngines()) do
      if not engine.isDuplicate then
        local ok, err = pcall(donorResolver.resolve, engine.folder, engine.part)
        count = count + 1
        if not ok then table.insert(refused, engine.id .. (engine.mod and " (mod)" or "") .. ": " .. tostring(err):gsub("^.*:%d+: ", "")) end
        if count % 5 == 0 then t.frames() end
      end
    end
    t.note(count .. " engines, " .. #refused .. " refused")
    for _, text in ipairs(refused) do t.note(text) end
    for _, text in ipairs(refused) do t.check("only engines of mods are refused", text:find("(mod)", 1, true), text) end
  end},
  {name = "Swaps: the clutch counts the boost the wastegate lets through", run = function(t)
    local own = {mainEngine = newEngine({torque = curve(200, 6000), turbocharger = "turbo"}), turbo = {wastegateStart = 10, wastegateLimit = 10, pressurePSI = {{0, 0}, {100000, 20}, {200000, 40}}}}
    local before = engineStats.measure(own)
    t.near("200 Nm less 15 Nm of friction, and 10 PSI", before.torque, 296, 0.02)
    local new = {mainEngine = newEngine({torque = curve(600, 6000)}), clutch = {lockTorque = 400}}
    drivetrainMatch.applyTorque(new, before)
    t.check("the clutch holds 600 Nm", new.clutch.lockTorque >= 600, new.clutch.lockTorque)
  end},
  {name = "Swaps: a truck engine in a car that says nothing about its revs", run = function(t)
    local vehicle = {mainEngine = newEngine({torque = curve(2500, 2100), maxRPM = 2100, idleRPM = 600})}
    drivetrainMatch.apply(vehicle, {redline = 6500, torque = 200})
    drivetrainMatch.lowerDefaults(vehicle)
    local controller = vehicle.vehicleController
    t.check("it can launch", (controller.clutchLaunchStartRPM or 2000) < 2100 * 0.6, controller.clutchLaunchStartRPM)
    t.check("it can shift up", (controller.lowShiftUpRPM or 2500) < 2100, controller.lowShiftUpRPM)
    t.check("at full throttle too", (controller.highShiftUpRPM or 5000) < 2100, controller.highShiftUpRPM)
    vehicle = {mainEngine = newEngine({maxRPM = 9000, torque = curve(300, 9000)})}
    drivetrainMatch.apply(vehicle, {redline = 6500, torque = 200})
    drivetrainMatch.lowerDefaults(vehicle)
    t.check("a high-revving one leaves it to the game", next(vehicle.vehicleController) == nil)
    -- With a gearbox swap on top, in the order of swapper.lua.
    vehicle = {mainEngine = newEngine(), gearbox = {gearRatios = {-3, 0, 3, 2, 1}}}
    drivetrainMatch.apply(vehicle, {redline = 6500, torque = 200})
    shiftMatch.apply(vehicle, {gearbox = {type = "automaticGearbox"}, sections = {vehicleController = {calculateOptimalLoadShiftPoints = true}}}, engineStats.measure(vehicle), true)
    drivetrainMatch.lowerDefaults(vehicle)
    t.check("a new gearbox lets the game work out the full throttle shifts", vehicle.vehicleController.calculateOptimalLoadShiftPoints == true)
  end},
  {name = "Swaps: two engines on one tank", run = function(t)
    local vehicle = {powertrain = {{type = "combustionEngine", name = "mainEngine"}, {type = "combustionEngine", name = "rearEngine"}},
      mainEngine = newEngine({requiredEnergyType = "diesel", energyStorage = "mainTank"}), rearEngine = {requiredEnergyType = "gasoline", energyStorage = {"mainTank"}},
      energyStorage = {{type = "fuelTank", name = "mainTank"}}, mainTank = {energyType = "gasoline"}}
    drivetrainMatch.apply(vehicle, {redline = 6000, torque = 200})
    t.equal("the tank has the new fuel", vehicle.mainTank.energyType, "diesel")
    t.equal("and the other engine takes it", vehicle.rearEngine.requiredEnergyType, "diesel")
  end},
  {name = "Swaps: a truck engine on a CVT", run = function(t)
    t.loadCatalog()
    t.spawn("sunburst2", "base_CVT")
    local before, vehicleId = t.car(readCVT), t.state().vehicleId
    t.check("the car has a map of its revs", before.top > 0)
    local engine = find(t, "us_semi", "us_semi_engine_V8")
    local info = t.rebuild("the truck engine", function() simpleTune_swapper.swap(vehicleId, engine) end)
    t.check("it is in", info.swap and info.swap.applied)
    t.check("the map suits it", t.car(readCVT).top <= t.car(readCVT).redline, t.car(readCVT).top)
    t.drive(15)
    local car = t.car(readCVT)
    t.note(string.format("map up to %.0f RPM before, %.0f now, redline %.0f, ratio %.2f of %.2f, %.0f km/h", before.top, car.top, car.redline, car.ratio, car.highest, car.speed * 3.6))
    t.check("it leaves the lowest ratio", car.ratio < car.highest * 0.95, car.ratio)
  end},
  {name = "Swaps: an engine that can't start leaves the car its own", run = function(t)
    t.loadCatalog()
    t.spawn("covet", "15zxi_M")
    t.expectLog("Could not swap to engine")
    local vehicleId, original = t.state().vehicleId, engineCheck.apply
    engineCheck.apply = function(engine) engine.idleRPM = nil original(engine) end
    local ok, err = pcall(t.rebuild, "the bad engine", function() simpleTune_swapper.swap(vehicleId, find(t, "scintilla", "scintilla_engine_5.0_v10")) end)
    engineCheck.apply = original
    t.check("the car comes back", ok, err)
    local info = t.state().info
    t.check("with its own engine", info and info.hasEngine and info.swap and not info.swap.applied)
    t.tab("engine")
    t.rebuild("the way back", function() t.click("Restore original") end)
    t.check("nothing is left of it", t.state().info.swap == nil)
  end},
  {name = "Swaps: a way back for a car that has lost its engine", run = function(t)
    t.loadCatalog()
    t.spawn("covet", "15zxi_M")
    t.expectLog("Could not swap to engine")
    local vehicleId, ownPart = t.state().vehicleId, t.state().info.partName
    t.rebuild("the swap", function() simpleTune_swapper.swap(vehicleId, find(t, "scintilla", "scintilla_engine_5.0_v10")) end)
    local tree = vehicleConfig.getPartsTree(vehicleId)
    require("simpleTune/parts/slotTree").findPart(tree, ownPart).chosenPartName = ""
    t.rebuild("no engine at all", function() vehicleConfig.save(vehicleId, vehicleConfig.getEntry(vehicleId), tree) end)
    t.check("the car has no engine", not t.state().info.hasEngine)
    t.tab("engine")
    t.shot("swaps no engine")
    t.rebuild("the way back", function() t.click("Restore original") end)
    t.check("the swap is gone", not simpleTune_swapper.hasRequest(vehicleId, "engine"))
  end}
}
