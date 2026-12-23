-- SimpleTune: key figures of the engine in a vehicle, used to compare two engines.
-- Torque and power are rough peaks including boost, not exact figures.

local M = {}

local boostGain = require("simpleTune/index/boostGain")
local enginePower = require("simpleTune/index/enginePower")

local torquePerPSI = 0.06 -- extra torque per PSI of boost, from the game's turbocharger.lua and supercharger.lua

local function getTurboBoost(vehicle, engine)
  local turbo = engine.turbocharger and vehicle[engine.turbocharger]
  if type(turbo) ~= "table" then return 0 end
  local boost = 0
  for _, row in ipairs(turbo.pressurePSI or {}) do
    boost = math.max(boost, tonumber(row[2]) or 0)
  end
  return math.min(boost, math.max(boostGain.getAllowedPSI(turbo), 0))
end

local function getSuperchargerBoost(vehicle, engine)
  local supercharger = engine.supercharger and vehicle[engine.supercharger]
  if type(supercharger) ~= "table" then return 0 end
  local blowerRPM = (tonumber(engine.maxRPM) or 0) * (tonumber(supercharger.gearRatio) or 1)
  return (tonumber(supercharger.pressurePSIPer1kRPM) or 0) * blowerRPM / 1000
end

-- With both fitted the game lets each one multiply the torque the other has already raised,
-- so their factors are multiplied and their pressures are not added up.
local function getBoostFactor(vehicle, engine)
  return (1 + torquePerPSI * getTurboBoost(vehicle, engine)) * (1 + torquePerPSI * getSuperchargerBoost(vehicle, engine))
end

-- The rev limiter, not maxRPM, decides the usable range (see combustionEngine.lua).
local function getRedline(engine)
  if engine.hasRevLimiter == false then return tonumber(engine.maxRPM) end
  return tonumber(engine.revLimiterRPM) or tonumber(engine.maxRPM)
end

-- torque and powerKW are missing if the torque curve can't be read.
function M.measure(vehicle)
  local engine = vehicle.mainEngine
  local stats = {redline = getRedline(engine)}
  local peaks = enginePower.getPeaks(engine)
  if peaks then
    local boostFactor = getBoostFactor(vehicle, engine)
    stats.torque = peaks.torque * boostFactor
    stats.powerKW = peaks.powerKW * boostFactor
  end
  return stats
end

return M
