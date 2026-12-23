-- SimpleTune: GE <-> vehicle bridge.
-- Responsibility: load the vehicle-side module into the current vehicle, send
-- it commands, and store the latest state it reports. Nothing else in the mod
-- should talk to vehicle Lua directly.

local M = {}

M.dependencies = {"simpleTune_swapper"}

local names = require("simpleTune/names")

local logTag = "simpleTune"

local vehicleId       -- vehicle we are attached to, nil if none
local info            -- engine details, sent after every spawn and vehicle switch
local result          -- peak power and torque after tuning
local live            -- fast-changing values, only sent while live is enabled
local liveEnabled = false
local liveUsers = {}  -- who wants live values now: "window", "pins"

local function sendCommand(command)
  local vehicle = vehicleId and getObjectByID(vehicleId)
  if not vehicle then return false end
  vehicle:queueLuaCommand(command)
  return true
end

local function sendLiveState(enabled)
  sendCommand(string.format("if simpleTuneVlua then simpleTuneVlua.setLive(%s) end", tostring(enabled)))
end

local function getPartDisplayName(partName)
  local ok, name = pcall(function()
    local vehicleData = core_vehicle_manager.getVehicleData(vehicleId)
    return names.translate(vehicleData.vdata.activePartsData[partName].information.name)
  end)
  return ok and name or partName or "Unknown engine"
end

local function getVehicleName()
  local ok, name = pcall(function()
    return names.translate(core_vehicle_manager.getVehicleData(vehicleId).vdata.information.name)
  end)
  return ok and name or "Unknown vehicle"
end

local function attach(newVehicleId)
  if vehicleId ~= newVehicleId then sendLiveState(false) end -- quiet the previous vehicle

  vehicleId, info, result, live = newVehicleId, nil, nil, nil
  if sendCommand('extensions.load("simpleTuneVlua") if simpleTuneVlua then simpleTuneVlua.sendInfo() end') then
    sendLiveState(liveEnabled)
  end
end

-- user: who asks, so that the car keeps sending while anyone still wants the values.
local function setLive(enabled, user)
  liveUsers[user or "window"] = enabled == true or nil
  local wanted = next(liveUsers) ~= nil
  if wanted == liveEnabled then return end
  liveEnabled = wanted
  if not liveEnabled then live = nil end
  sendLiveState(liveEnabled)
end

-- For when the mod is unloaded: nobody is left to read the values, so the car stops
-- sending them. Sent in any case, as only the car knows whether it still does.
local function stopLive()
  table.clear(liveUsers)
  liveEnabled, live = false, nil
  local ok, err = pcall(sendLiveState, false) -- the game may be closing
  if not ok then log("W", logTag, "Could not stop the car's live values: " .. tostring(err)) end
end

local function applyTune(settings)
  return sendCommand(string.format("if simpleTuneVlua then simpleTuneVlua.applyTune(%s) end", serialize(settings)))
end

local function applyTires(settings)
  return sendCommand(string.format("if simpleTuneVlua then simpleTuneVlua.applyTires(%s) end", serialize(settings)))
end

local function applyChassis(settings)
  return sendCommand(string.format("if simpleTuneVlua then simpleTuneVlua.applyChassis(%s) end", serialize(settings)))
end

local function applyBody(settings)
  return sendCommand(string.format("if simpleTuneVlua then simpleTuneVlua.applyBody(%s) end", serialize(settings)))
end

local state = {} -- reused, as the window asks for it many times per frame

-- Treat the result as read-only. It is only valid until the next call.
local function getState()
  state.vehicleId, state.info, state.result, state.live = vehicleId, info, result, live
  return state
end

-- A respawn or part change gives the vehicle a new Lua VM but keeps its ID,
-- so the vehicle-side module has to be loaded again.
local function onVehicleSpawned(spawnedId)
  if spawnedId == vehicleId then attach(spawnedId) end
end

local function onSimpleTuneInfo(senderId, data)
  if senderId ~= vehicleId then return end -- late message from a previous vehicle
  if type(data) ~= "table" then return end
  info = data
  info.vehicleName = getVehicleName()
  if not info.hasEngine then
    log("I", logTag, "Engine: none")
    -- Raised anyway: tires, suspension, steering and weight don't need an engine.
    extensions.hook("onSimpleTuneEngineReady", vehicleId, info)
    return
  end
  local swap = simpleTune_swapper.getSwap(vehicleId)
  info.swap, info.gearboxSwap = swap, simpleTune_swapper.getGearboxSwap(vehicleId)
  info.displayName = swap and swap.applied and swap.name or getPartDisplayName(info.partName)
  log("I", logTag, string.format("Engine: %s (%s, max %.0f RPM, turbo: %s, supercharger: %s)",
    tostring(info.displayName), tostring(info.deviceType), tonumber(info.maxRPM) or 0,
    tostring(info.hasTurbocharger), tostring(info.hasSupercharger)))
  extensions.hook("onSimpleTuneEngineReady", vehicleId, info)
end

local function onSimpleTuneResult(senderId, data)
  if senderId == vehicleId and type(data) == "table" then result = data end
end

-- The car sends an empty table when it can't read its values, so that no old ones stay on show.
local function onSimpleTuneLive(senderId, data)
  if senderId == vehicleId and liveEnabled then live = type(data) == "table" and next(data) ~= nil and data or nil end
end

M.onVehicleSpawned = onVehicleSpawned
M.onSimpleTuneInfo = onSimpleTuneInfo
M.onSimpleTuneResult = onSimpleTuneResult
M.onSimpleTuneLive = onSimpleTuneLive
M.onExtensionUnloaded = stopLive

M.attach = attach
M.setLive = setLive
M.stopLive = stopLive
M.applyTune = applyTune
M.applyTires = applyTires
M.applyChassis = applyChassis
M.applyBody = applyBody
M.getState = getState

return M
