-- SimpleTune: engine swaps, the turbo and supercharger kits fitted on top, and the
-- swap gearbox. The choices are stored in the vehicle's config, so they survive resets.
-- The game calls onJbeamLoadingPhase1 each time it assembles a vehicle, and the
-- engine data is replaced there, in memory. No game or vehicle file is changed.

local M = {}

local boostKit = require("simpleTune/swap/boostKit")
local cooling = require("simpleTune/swap/cooling")
local donorResolver = require("simpleTune/swap/donorResolver")
local drivetrainMatch = require("simpleTune/swap/drivetrainMatch")
local engineGraft = require("simpleTune/swap/engineGraft")
local engineStats = require("simpleTune/swap/engineStats")
local gearboxGraft = require("simpleTune/swap/gearboxGraft")
local zf8hp70 = require("simpleTune/swap/zf8hp70")
local vehicleConfig = require("simpleTune/vehicleConfig")

local logTag = "simpleTune"
local resultKey = "simpleTuneSwap" -- our entries in the finished vehicle data
local kitsKey = "simpleTuneKits"
local gearboxKey = "simpleTuneGearbox"

local swapGearboxes = {[zf8hp70.id] = zf8hp70}

local function hasCombustionEngine(vehicle)
  if type(vehicle.mainEngine) ~= "table" then return false end
  for _, device in pairs(vehicle.powertrain or {}) do
    if type(device) == "table" and device.name == "mainEngine" then
      return device.type == "combustionEngine"
    end
  end
  return false
end

local function swapEngine(vehicle, request)
  if not hasCombustionEngine(vehicle) then error("this vehicle has no combustion engine to replace") end
  -- The donor is complete before the vehicle is touched, so a bad donor leaves it stock.
  local donor = donorResolver.resolve(request.folder, request.part, request.parts)
  local before = engineStats.measure(vehicle)
  local oldEngine = vehicle.mainEngine
  engineGraft.apply(vehicle, donor)

  -- The new engine is in from here on, so a problem below is only worth a warning.
  -- Each step has its own guard, so one that fails doesn't keep the other from running.
  local ok, err = pcall(cooling.apply, vehicle, oldEngine)
  if not ok then log("W", logTag, "Could not match the cooling to the engine: " .. tostring(err)) end
  ok, err = pcall(drivetrainMatch.apply, vehicle, before)
  if not ok then log("W", logTag, "Could not match the drivetrain to the engine: " .. tostring(err)) end
end

-- A folder or part name from a car's config, which can be edited by hand. A few official part
-- names hold a comma.
local function isPlainName(name)
  return type(name) == "string" and name:match("^[%w_%-%.,]+$") ~= nil and not name:find("..", 1, true)
end

local function swapFromConfig(vehicleId, vehicle, entry)
  local request = entry.engine
  if not request then return end
  if type(request) ~= "table" or not isPlainName(request.folder) or not isPlainName(request.part) then
    log("E", logTag, "Ignoring an engine swap with an unusable engine name")
    vehicle[resultKey] = {applied = false, name = "Unknown engine"}
    return
  end

  local ok, err = pcall(swapEngine, vehicle, request)
  vehicle[resultKey] = {applied = ok, id = request.id, name = request.name}
  if ok then
    log("I", logTag, string.format("Vehicle %s now has engine %s", tostring(vehicleId), request.id))
  else
    log("E", logTag, string.format("Could not swap to engine %s: %s", tostring(request.id), tostring(err)))
  end
end

local function isPart(request)
  return type(request) == "table" and isPlainName(request.folder) and isPlainName(request.part)
end

-- After the engine swap, so that a kit ends up on the engine the car really has.
local function fitKits(vehicle, entry)
  local kits = {}
  for _, kind in ipairs(boostKit.kinds) do
    local request = type(entry.kits) == "table" and entry.kits[kind] or nil
    if isPart(request) then
      kits[kind] = request
    elseif request ~= nil then
      log("E", logTag, "Ignoring a " .. kind .. " kit with an unusable part name")
    end
  end
  if next(kits) == nil then return end
  if not hasCombustionEngine(vehicle) then
    log("W", logTag, "This vehicle has no combustion engine, so its turbo and supercharger kits are left out")
    return
  end
  vehicle[kitsKey] = boostKit.apply(vehicle, kits)
end

-- Last, so that the gearbox is set up for the engine the car really ends up with.
local function fitGearbox(vehicleId, vehicle, entry)
  local request = entry.gearbox
  if not request then return end
  local data = swapGearboxes[request.id]
  if not data then
    log("E", logTag, "Ignoring an unknown swap gearbox: " .. tostring(request.id))
    return
  end
  local ok, err = pcall(gearboxGraft.apply, vehicle, data)
  vehicle[gearboxKey] = {applied = ok, id = data.id, name = data.name, ratedTorque = data.ratedTorque,
    problem = not ok and tostring(err) or nil}
  if ok then
    log("I", logTag, string.format("Vehicle %s now has gearbox %s", tostring(vehicleId), data.id))
  else
    log("E", logTag, string.format("Could not fit gearbox %s: %s", data.id, tostring(err)))
  end
end

local function onJbeamLoadingPhase1(_, vehicleId, vehicle, _, config)
  if type(config) ~= "table" or type(config[vehicleConfig.key]) ~= "table" then return end
  local entry = vehicleConfig.clean(config[vehicleConfig.key])
  swapFromConfig(vehicleId, vehicle, entry)
  local ok, err = pcall(fitKits, vehicle, entry)
  if not ok then log("E", logTag, "Could not fit the turbo and supercharger kits: " .. tostring(err)) end
  fitGearbox(vehicleId, vehicle, entry)
end

-- Called from the window's draw code, so a problem is logged instead of raised.
local function setEngineRequest(vehicleId, request)
  local ok, err = pcall(function()
    local entry = vehicleConfig.getEntry(vehicleId)
    entry.engine = request
    vehicleConfig.save(vehicleId, entry)
  end)
  if not ok then log("E", logTag, "Could not change the engine: " .. tostring(err)) end
end

-- engine is an entry from simpleTune_catalog. The vehicle is rebuilt in place.
local function swap(vehicleId, engine)
  log("I", logTag, "Swapping to engine " .. engine.id)
  setEngineRequest(vehicleId, {id = engine.id, folder = engine.folder, part = engine.part, name = engine.displayName})
end

local function restore(vehicleId)
  log("I", logTag, "Restoring the original engine")
  setEngineRequest(vehicleId, nil)
end

local function getResult(vehicleId, key)
  local data = vehicleId and core_vehicle_manager.getVehicleData(vehicleId)
  return data and data.vdata and data.vdata[key]
end

-- nil if the vehicle has its own engine, otherwise {applied, id, name}
local function getSwap(vehicleId) return getResult(vehicleId, resultKey) end

-- "turbocharger" or "supercharger" -> {applied, id, name} for each kit on the vehicle
local noKits = {} -- shared, so that asking every frame creates nothing; never changed
local function getKits(vehicleId) return getResult(vehicleId, kitsKey) or noKits end

-- nil if the car has its own gearbox, otherwise {applied, id, name, ratedTorque, problem}
local function getGearbox(vehicleId) return getResult(vehicleId, gearboxKey) end

-- The swap gearboxes there are: {id, name, ...}, see swap/zf8hp70.lua.
local function getSwapGearbox(id) return swapGearboxes[id] end

M.onJbeamLoadingPhase1 = onJbeamLoadingPhase1
M.getGearbox = getGearbox
M.getSwapGearbox = getSwapGearbox

M.swap = swap
M.restore = restore
M.getSwap = getSwap
M.getKits = getKits

return M
