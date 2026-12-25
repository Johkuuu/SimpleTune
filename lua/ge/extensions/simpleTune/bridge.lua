-- SimpleTune: GE <-> vehicle bridge.
-- Responsibility: load the vehicle-side module into the current vehicle, send
-- it commands, and store the latest state it reports. Nothing else in the mod
-- should talk to vehicle Lua directly.

local M = {}

M.dependencies = {"simpleTune_swapper"}

local names = require("simpleTune/names")
local vehicleConfig = require("simpleTune/vehicleConfig")

local logTag = "simpleTune"

local vehicleId       -- vehicle we are attached to, nil if none
local info            -- engine details, sent after every spawn and vehicle switch
local result          -- peak power and torque after tuning
local live            -- fast-changing values, only sent while live is enabled
local liveEnabled = false
local liveUsers = {}  -- who wants live values now: "window", "pins"
local build           -- what that vehicle is built from, read when it is sent its first settings
local sent = {}       -- vehicleId -> {function name -> {command, build}}, the settings every car runs now
local reloaded = {}   -- vehicleId -> true, cars without the player that can have lost those settings

local loadCommand = 'extensions.load("simpleTuneVlua") '
-- The functions of simpleTuneVlua that take settings, in the order a rebuilt car gets them back.
local settingFunctions = {"applyTune", "applyTires", "applyChassis", "applyBody"}

-- id: the vehicle, the one we are attached to if it is not given.
local function sendCommand(command, id)
  id = id or vehicleId
  local vehicle = id and getObjectByID(id)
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
  if vehicleId ~= newVehicleId then
    sendLiveState(false) -- quiet the previous vehicle
    -- It can have been rebuilt just before, without a chance for the tuners to send it anything.
    if vehicleId and sent[vehicleId] then reloaded[vehicleId] = true end
  end

  vehicleId, info, result, live, build = newVehicleId, nil, nil, nil, nil
  if sendCommand(loadCommand .. "if simpleTuneVlua then simpleTuneVlua.sendInfo() end") then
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

-- name: one of settingFunctions. id: see sendCommand. Only what has reached the car is
-- remembered as what it runs.
local function apply(name, settings, id)
  id = id or vehicleId
  local command = string.format("if simpleTuneVlua then simpleTuneVlua.%s(%s) end", name, serialize(settings))
  if not sendCommand(command, id) then return false end
  local isOwn = id == vehicleId
  if isOwn and not build then build = vehicleConfig.getBuildKey(id) end
  sent[id] = sent[id] or {}
  sent[id][name] = {command = command, build = isOwn and build or vehicleConfig.getBuildKey(id)}
  return true
end

local state = {} -- reused, as the window asks for it many times per frame

-- Treat the result as read-only. It is only valid until the next call.
local function getState()
  state.vehicleId, state.info, state.result, state.live = vehicleId, info, result, live
  return state
end

-- A respawn or part change gives the vehicle a new Lua VM but keeps its ID,
-- so the vehicle-side module has to be loaded again. A tuned car the player is not in, for
-- example one driven by the AI, gets its settings back in the next frame: if it turns out to be
-- another car picked in its place, onVehicleReplaced comes first. Other parts can change what a car
-- takes, so it only gets back what it was sent with the parts it has now.
--
-- The player's own car gets nothing back from here before the player leaves it. Instead it reports
-- itself, which raises onSimpleTuneEngineReady, and every tuner (tuner.lua, liveTuner.lua) then checks
-- its settings against the rebuilt car and sends them, stock or not. A new kind of settings has to do
-- the same and needs a line in settingFunctions. tests/rebuild.lua checks both ways.
local function onVehicleSpawned(spawnedId)
  if spawnedId == vehicleId then
    attach(spawnedId)
  elseif sent[spawnedId] then
    reloaded[spawnedId] = true
  end
end

local function onUpdate()
  if next(reloaded) == nil then return end
  for id in pairs(reloaded) do
    local vehicle = id ~= vehicleId and sent[id] and getObjectByID(id)
    if vehicle then
      local buildNow = vehicleConfig.getBuildKey(id)
      vehicle:queueLuaCommand(loadCommand)
      for _, name in ipairs(settingFunctions) do
        local last = sent[id][name]
        if last and last.build == buildNow then vehicle:queueLuaCommand(last.command) end
      end
    end
  end
  table.clear(reloaded)
end

local function onVehicleGone(goneId) sent[goneId], reloaded[goneId] = nil, nil end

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
M.onVehicleReplaced = onVehicleGone
M.onVehicleDestroyed = onVehicleGone
M.onUpdate = onUpdate
M.onSimpleTuneInfo = onSimpleTuneInfo
M.onSimpleTuneResult = onSimpleTuneResult
M.onSimpleTuneLive = onSimpleTuneLive
M.onExtensionUnloaded = stopLive

M.attach = attach
M.setLive = setLive
M.stopLive = stopLive
M.applyTune = function(settings) return apply("applyTune", settings) end
M.applyTires = function(settings) return apply("applyTires", settings) end
M.applyChassis = function(settings) return apply("applyChassis", settings) end
M.applyBody = function(settings, id) return apply("applyBody", settings, id) end -- id: for a car the player is not in
M.getState = getState

return M
