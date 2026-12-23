-- SimpleTune: vehicle-side module, runs inside each vehicle's own Lua VM.
-- Responsibility: talk to GE Lua (simpleTune/bridge.lua): report the powertrain
-- and pass settings on to the tuning modules in lua/vehicle/simpleTune/.

local M = {}

local logTag = "simpleTune"
local body = require("simpleTune/body")
local chassis = require("simpleTune/chassis")
local driveDevices = require("simpleTune/driveDevices")
local dynoRun = require("simpleTune/dynoRun")
local liveData = require("simpleTune/liveData")
local tires = require("simpleTune/tires")
local combustionTuning = require("simpleTune/tuning")
local electricTuning = require("simpleTune/electricTuning")

local liveInterval = 0.1 -- seconds between live updates

local tuning = combustionTuning -- chosen when the vehicle is loaded
local liveEnabled = false
local liveTimer = 0
-- The settings last received, by kind (tune, tires, chassis, body). This VM outlives a
-- GE Lua reload, so the GE side takes them back from here instead of sending stock.
local applied = {}

-- Combustion engines are always called "mainEngine". Electric cars use other
-- names, so fall back to whichever device drives the wheels.
local function findEngine()
  local engine = powertrain.getDevice("mainEngine")
  if engine then return engine end

  local devices = powertrain.getAllWheelPropulsionDevices()
  table.sort(devices, function(a, b) return a.name < b.name end)
  return devices[1]
end

local function findPartName(deviceName)
  for _, row in pairs(v.data.powertrain or {}) do
    if row.name == deviceName then return row.partOrigin end
  end
end

local function isFitted(forcedInduction)
  return forcedInduction ~= nil and forcedInduction.isExisting == true
end

-- nil if the drivetrain can't be read. The parts menu then lists everything.
local function readDevices()
  local ok, devices = pcall(driveDevices.read)
  if ok then return devices end
  log("W", logTag, "Could not read the drivetrain devices: " .. tostring(devices))
end

local function collectInfo()
  local engine = findEngine()
  if not engine then
    -- Tires, suspension, steering and weight don't need an engine.
    return {hasEngine = false, tires = tires.getInfo(), chassis = chassis.getInfo(), body = body.getInfo(),
      applied = applied}
  end

  return {
    hasEngine = true,
    deviceName = engine.name,
    deviceType = engine.type,
    partName = findPartName(engine.name),
    maxRPM = engine.maxRPM,
    hasTurbocharger = isFitted(engine.turbocharger),
    hasSupercharger = isFitted(engine.supercharger),
    stock = tuning.getStockInfo(), -- nil if the engine can't be tuned
    tires = tires.getInfo(), -- nil if they could not be read
    chassis = chassis.getInfo(),
    body = body.getInfo(),
    devices = readDevices(), -- see driveDevices.lua
    applied = applied
  }
end

-- "Not a number" can't be written out and read back, so such a value is left out.
local function dropBadNumbers(data)
  for key, value in pairs(data) do
    if type(value) == "table" then
      dropBadNumbers(value)
    elseif value ~= value then
      data[key] = nil
    end
  end
  return data
end

local function sendToGE(hookName, data)
  -- A hook is safe even if SimpleTune is no longer loaded on the GE side.
  obj:queueGameEngineLua(string.format("extensions.hook(%q, %d, %s)", hookName, objectId, serialize(dropBadNumbers(data))))
end

local function sendInfo()
  local ok, result = pcall(collectInfo)
  if not ok then
    log("E", logTag, "Could not read the powertrain: " .. tostring(result))
    result = {hasEngine = false}
  end
  sendToGE("onSimpleTuneInfo", result)
end

local function setLive(enabled)
  liveEnabled = enabled == true
  liveTimer = 0
end

-- settings: see simpleTune/tuner.lua on the GE side
local function applyTune(settings)
  applied.tune = settings
  tuning.apply(settings)
end

-- settings: see simpleTune/tireTuner.lua on the GE side
local function applyTires(settings)
  applied.tires = settings
  tires.apply(settings)
end

-- settings: see simpleTune/chassisTuner.lua on the GE side
local function applyChassis(settings)
  applied.chassis = settings
  chassis.apply(settings)
end

-- settings: see simpleTune/bodyTuner.lua on the GE side
local function applyBody(settings)
  applied.body = settings
  body.apply(settings)
end

local liveEngine -- found once, as looking it up ten times per second is wasteful
local liveError -- the last error of the live data, so that it is logged once and not ten times a second

local function updateGFX(dt)
  tires.update(dt)
  chassis.update(dt)
  body.update(dt)
  if tuning.update(dt) then
    local ok, result = pcall(tuning.getResult)
    if ok then
      sendToGE("onSimpleTuneResult", result)
    else
      log("W", logTag, "Could not read the engine's output: " .. tostring(result))
    end
  end
  if not liveEnabled then return end

  pcall(dynoRun.sample) -- without it the live data still works
  liveTimer = liveTimer + dt
  if liveTimer < liveInterval then return end
  liveTimer = 0

  local ok, data = pcall(liveData.read, liveEngine ~= nil and liveEngine.isBroken == true)
  if ok then
    liveError = nil
    sendToGE("onSimpleTuneLive", data)
  elseif liveError ~= tostring(data) then
    liveError = tostring(data)
    log("W", logTag, "Could not read the live data: " .. liveError)
    sendToGE("onSimpleTuneLive", {}) -- so that no old values stay on show
  end
  dynoRun.clear()
end

local function onExtensionLoaded()
  local engine = findEngine()
  liveEngine = engine
  local ok, err = pcall(liveData.init, engine)
  if not ok then log("W", logTag, "Live data is not available: " .. tostring(err)) end
  tuning = engine and engine.type == "electricMotor" and electricTuning or combustionTuning
  ok, err = pcall(function() tuning.init(engine) end)
  if not ok then log("E", logTag, "This engine can't be tuned: " .. tostring(err)) end
  ok, err = pcall(chassis.init)
  if not ok then log("E", logTag, "The suspension and brakes could not be read: " .. tostring(err)) end
  ok, err = pcall(body.init)
  if not ok then log("E", logTag, "The weight and aero could not be read: " .. tostring(err)) end
  ok, err = pcall(tires.init)
  if not ok then log("E", logTag, "The tires could not be read: " .. tostring(err)) end
end

-- Each part is reset on its own, so one that fails doesn't stop the others.
local function onReset()
  for name, module in pairs({tune = tuning, tires = tires, chassis = chassis, body = body}) do
    local ok, err = pcall(module.onReset)
    if not ok then log("E", logTag, string.format("Could not reset the %s: %s", name, tostring(err))) end
  end
end

M.onExtensionLoaded = onExtensionLoaded
M.onReset = onReset
M.updateGFX = updateGFX

M.sendInfo = sendInfo
M.setLive = setLive
M.applyTune = applyTune
M.applyTires = applyTires
M.applyChassis = applyChassis
M.applyBody = applyBody

return M
