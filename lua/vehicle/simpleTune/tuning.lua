-- SimpleTune (vehicle side): applies a complete set of tuning settings.
-- Responsibility: run the tuning modules in the right order and report the result.

local M = {}

local logTag = "simpleTune"

local torqueCurve = require("simpleTune/torqueCurve")
local revLimiter = require("simpleTune/revLimiter")
local boost = require("simpleTune/boost")
local clutches = require("simpleTune/clutches")
local shiftPoints = require("simpleTune/shiftPoints")
local durability = require("simpleTune/durability")
local exhaustFlow = require("simpleTune/exhaustFlow")
local exhaustSound = require("simpleTune/exhaustSound")
local exhaustTurbo = require("simpleTune/exhaustTurbo")
local driveline = require("simpleTune/driveline")
local gearing = require("simpleTune/gearing")
local powerSplit = require("simpleTune/powerSplit")
local peaks = require("simpleTune/peaks")

local engine   -- nil if this vehicle can't be tuned
local stockPeaks
local drivelineInfo
local settings -- last settings received
local isPending = false

-- Must run before anything is changed, because the modules remember the stock values.
function M.init(device)
  if not device or device.type ~= "combustionEngine" then return end
  stockPeaks = peaks.measure(device)
  for _, module in ipairs({torqueCurve, revLimiter, boost, clutches, shiftPoints, durability}) do module.init(device) end
  engine = device
  local hasExhaust, exhaustError = pcall(function()
    exhaustFlow.init(device)
    exhaustTurbo.init(device)
    exhaustSound.init(device)
  end)
  if not hasExhaust then log("W", logTag, "Could not read the exhaust: " .. tostring(exhaustError)) end

  -- The engine can be tuned even if an unusual drivetrain can't be read.
  local ok, err = pcall(function()
    drivelineInfo = driveline.getInfo()
    gearing.init()
    powerSplit.init()
  end)
  if not ok then
    drivelineInfo = nil
    log("W", logTag, "Could not read the drivetrain: " .. tostring(err))
  end
end

function M.isSupported()
  return engine ~= nil
end

local function applyAll()
  durability.apply(settings.indestructible == true)
  local isStraight = settings.exhaust == "straight" and exhaustSound.isSupported()
  revLimiter.apply(settings.revLimit, settings.cutStyle)
  exhaustSound.apply(settings.exhaust) -- after the rev limiter, which resets the popping
  exhaustTurbo.apply(isStraight, exhaustFlow.getRelief())
  boost.apply(settings.turboPSI, settings.superchargerPSI, engine.maxRPM)
  torqueCurve.apply(settings.power or 1, engine.maxRPM, isStraight and exhaustFlow.getChange or nil)
  clutches.apply(torqueCurve.getTorqueRatio())
  gearing.apply(settings.gearing)
  powerSplit.apply(settings.rearPower)
  shiftPoints.apply(engine, engine.maxRPM)
  engine:sendTorqueData(engine.torqueData) -- refreshes the game's torque curve app
end

-- Settings are applied on the next frame, so several changes at once cost nothing extra.
function M.apply(newSettings)
  settings = newSettings
  isPending = engine ~= nil
end

function M.onReset()
  if not engine or not settings then return end
  boost.onReset()
  isPending = true
end

-- Returns true when new settings have just been applied.
function M.update()
  if not engine then return false end
  durability.update()
  exhaustSound.update()
  if not isPending then return false end

  isPending = false
  local ok, err = pcall(applyAll)
  if not ok then log("E", logTag, "Could not apply the tune: " .. tostring(err)) end
  return ok
end

-- What the engine is like untouched, for the limits of the controls.
function M.getStockInfo()
  if not engine then return nil end
  local physicalRPM, torqueRating = durability.getLimits()
  return {
    power = stockPeaks.power, torque = stockPeaks.torque, nitrousPower = stockPeaks.nitrousPower, revLimit = revLimiter.getStockLimit(),
    physicalRPM = physicalRPM, torqueRating = torqueRating, boost = boost.getRanges(),
    driveline = drivelineInfo, rearPower = powerSplit.getStock(), hasExhaustSound = exhaustSound.isSupported()
  }
end

function M.getResult()
  local result = peaks.measure(engine)
  result.maxRPM = engine.maxRPM
  return result
end

return M
