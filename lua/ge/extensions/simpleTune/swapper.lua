-- SimpleTune: engine and gearbox swaps, and the turbo and supercharger kits.
-- What the player has chosen is stored in the vehicle's config, so it survives resets.
-- The game calls onJbeamLoadingPhase1 each time it assembles a vehicle, and the
-- parts' data is replaced there, in memory. No game or vehicle file is changed.

local M = {}

local antiLag = require("simpleTune/swap/antiLag")
local boostKit = require("simpleTune/swap/boostKit")
local cooling = require("simpleTune/swap/cooling")
local donorResolver = require("simpleTune/swap/donorResolver")
local drivetrainMatch = require("simpleTune/swap/drivetrainMatch")
local engineGraft = require("simpleTune/swap/engineGraft")
local engineStats = require("simpleTune/swap/engineStats")
local gearboxDonor = require("simpleTune/swap/gearboxDonor")
local gearboxGraft = require("simpleTune/swap/gearboxGraft")
local partNames = require("simpleTune/partNames")
local vehicleConfig = require("simpleTune/vehicleConfig")
local weightMatch = require("simpleTune/swap/weightMatch")

local logTag = "simpleTune"
local resultKey = "simpleTuneSwap" -- our entries in the finished vehicle data
local kitsKey = "simpleTuneKits"
local gearboxKey = "simpleTuneGearboxSwap"

local function hasCombustionEngine(vehicle)
  if type(vehicle.mainEngine) ~= "table" then return false end
  for _, device in pairs(vehicle.powertrain or {}) do
    if type(device) == "table" and device.name == "mainEngine" then
      return device.type == "combustionEngine"
    end
  end
  return false
end

-- What has to suit the new engine: each on its own, so one that fails doesn't keep the others
-- from running. The engine is in by then, so that is only worth a warning.
local function match(what, func, ...)
  local ok, err = pcall(func, ...)
  if not ok then log("W", logTag, "Could not match the car's " .. what .. " to the engine: " .. tostring(err)) end
end

-- before: the engineStats of the car's own engine. model: the car's vehicle folder. Returns the
-- weight of both engines, see weightMatch.lua, or nil if the car's weight could not be changed.
local function swapEngine(vehicle, request, before, model)
  if not hasCombustionEngine(vehicle) then error("this vehicle has no combustion engine to replace") end
  if not before then error("the car's own engine could not be measured") end
  -- The donor is complete before the vehicle is touched, so a bad donor leaves it stock.
  local donor = donorResolver.resolve(request.folder, request.part, request.parts, model)
  local oldEngine = vehicle.mainEngine
  engineGraft.apply(vehicle, donor)

  -- What depends on the kits as well is matched later, see matchWhole.
  match("cooling", cooling.apply, vehicle, oldEngine)
  match("drivetrain", drivetrainMatch.apply, vehicle, before)
  local isWeighed, weight = pcall(weightMatch.apply, vehicle, donor.weight)
  if isWeighed then return weight end
  log("W", logTag, "Could not match the car's weight to the engine: " .. tostring(weight))
end

local function swapFromConfig(vehicleId, vehicle, entry, before, model)
  local request = entry.engine
  if not request then return end
  if not partNames.isRequest(request) then
    log("E", logTag, "Ignoring an engine swap with an unusable engine name")
    vehicle[resultKey] = {applied = false, name = "Unknown engine"}
    return
  end

  local ok, result = pcall(swapEngine, vehicle, request, before, model)
  vehicle[resultKey] = {applied = ok, id = request.id, name = request.name, mod = request.mod, weight = ok and result or nil}
  if ok then
    log("I", logTag, string.format("Vehicle %s now has engine %s", tostring(vehicleId), tostring(request.id)))
  else
    log("E", logTag, string.format("Could not swap to engine %s: %s", tostring(request.id), tostring(result)))
  end
end

-- After the engine swap, so that a kit ends up on the engine the car really has.
local function fitKits(vehicle, entry)
  local kits = {}
  for _, kind in ipairs(boostKit.kinds) do
    local request = type(entry.kits) == "table" and entry.kits[kind] or nil
    if partNames.isRequest(request) then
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

-- What depends on all that was fitted together, the engine and both kits, is matched once.
-- Matching the clutch after each step would count a gain more than once.
local function matchWhole(vehicle, before)
  if not hasCombustionEngine(vehicle) then return end
  if before then match("clutch strength", drivetrainMatch.applyTorque, vehicle, before) end
  local isChanged = vehicle[resultKey] and vehicle[resultKey].applied
  for _, kit in pairs(vehicle[kitsKey] or {}) do isChanged = isChanged or kit.applied end
  if not isChanged then return end
  match("radiator", cooling.matchPower, vehicle)
  match("anti-lag", antiLag.removeWithoutTurbo, vehicle)
end

local function changeEngine(vehicleId, vehicle, entry, model)
  -- The car as it came, measured before anything is fitted. Nil if that fails.
  local isMeasured, before = pcall(function() return hasCombustionEngine(vehicle) and engineStats.measure(vehicle) or nil end)
  if not isMeasured then log("W", logTag, "Could not measure the car's own engine: " .. tostring(before)) end
  swapFromConfig(vehicleId, vehicle, entry, isMeasured and before or nil, model)
  local ok, err = pcall(fitKits, vehicle, entry)
  if not ok then log("E", logTag, "Could not fit the turbo and supercharger kits: " .. tostring(err)) end
  matchWhole(vehicle, isMeasured and before or nil)
end

-- Last, so that the gearbox is matched to the engine the car ends up with.
local function swapGearbox(vehicleId, vehicle, request, model)
  local ok, err = pcall(function()
    if not partNames.isRequest(request) then error("its name is not usable") end
    if not hasCombustionEngine(vehicle) then error("this vehicle has no combustion engine") end
    gearboxGraft.apply(vehicle, gearboxDonor.resolve(request.folder, request.part, model), engineStats.measure(vehicle))
  end)
  vehicle[gearboxKey] = {applied = ok, id = request.id, name = request.name or "Unknown gearbox", mod = request.mod}
  if ok then
    log("I", logTag, string.format("Vehicle %s now has gearbox %s", tostring(vehicleId), tostring(request.id)))
  else
    log("E", logTag, string.format("Could not swap to gearbox %s: %s", tostring(request.id), tostring(err)))
  end
end

local function onJbeamLoadingPhase1(_, vehicleId, vehicle, _, config)
  if type(config) ~= "table" or type(config[vehicleConfig.key]) ~= "table" then return end
  local entry = vehicleConfig.clean(config[vehicleConfig.key])
  if entry.engine or entry.kits then changeEngine(vehicleId, vehicle, entry, config.model) end
  if entry.gearbox then swapGearbox(vehicleId, vehicle, entry.gearbox, config.model) end
  if vehicle[resultKey] and vehicle[resultKey].applied then match("shift points", drivetrainMatch.lowerDefaults, vehicle) end
end

-- Called from the window's draw code, so a problem is logged instead of raised. The vehicle
-- is rebuilt in place.
-- key: "engine" or "gearbox". chosen: an entry from simpleTune_catalog, nil for the car's own one.
local function setRequest(vehicleId, key, chosen)
  log("I", logTag, chosen and "Swapping to " .. key .. " " .. chosen.id or "Restoring the original " .. key)
  local ok, err = pcall(function()
    local entry = vehicleConfig.getEntry(vehicleId)
    local isRetry = chosen and entry[key] and entry[key].id == chosen.id -- it failed before, and keeps its parts
    entry[key] = isRetry and entry[key] or chosen and {id = chosen.id, folder = chosen.folder, part = chosen.part, name = chosen.displayName, mod = chosen.mod}
    vehicleConfig.save(vehicleId, entry)
  end)
  if not ok then log("E", logTag, "Could not change the " .. key .. ": " .. tostring(err)) end
end

local function getResult(vehicleId, key)
  local data = vehicleId and core_vehicle_manager.getVehicleData(vehicleId)
  return data and data.vdata and data.vdata[key]
end

-- True if a swap is stored for the car, also when the car could not start with it. Asked every
-- frame, so it reads the stored entry as it is and copies nothing.
local function hasRequest(vehicleId, key)
  local data = vehicleId and core_vehicle_manager.getVehicleData(vehicleId)
  local entry = data and data.config and data.config[vehicleConfig.key]
  return type(entry) == "table" and entry[key] ~= nil
end

-- nil if the vehicle has its own engine or gearbox, otherwise {applied, id, name, mod}. An
-- engine also has weight = {own, new}: the car's own engine and this one in kg, nil if the
-- car's weight is unchanged.
local function getSwap(vehicleId) return getResult(vehicleId, resultKey) end
local function getGearboxSwap(vehicleId) return getResult(vehicleId, gearboxKey) end

-- "turbocharger" or "supercharger" -> {applied, id, name} for each kit on the vehicle
local noKits = {} -- shared, so that asking every frame creates nothing; never changed
local function getKits(vehicleId) return getResult(vehicleId, kitsKey) or noKits end

M.onJbeamLoadingPhase1 = onJbeamLoadingPhase1

M.swap = function(vehicleId, engine) setRequest(vehicleId, "engine", engine) end
M.restore = function(vehicleId) setRequest(vehicleId, "engine", nil) end
M.getSwap = getSwap
M.swapGearbox = function(vehicleId, gearbox) setRequest(vehicleId, "gearbox", gearbox) end
M.restoreGearbox = function(vehicleId) setRequest(vehicleId, "gearbox", nil) end
M.getGearboxSwap = getGearboxSwap
M.getKits = getKits
M.hasRequest = hasRequest

return M
