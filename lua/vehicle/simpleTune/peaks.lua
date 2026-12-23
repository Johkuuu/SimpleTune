-- SimpleTune (vehicle side): peak output figures and the torque curve for the player.
-- Nitrous only works while it is armed, so its share is reported separately.

local M = {}

local dynoCurve = require("simpleTune/dynoCurve")

local function getDataWithoutNitrous(engine)
  local nitrous = engine.nitrousOxideInjection
  nitrous.isExisting = false -- only for this one calculation
  local ok, data = pcall(engine.getTorqueData, engine)
  nitrous.isExisting = true
  if not ok then error(data) end
  return data
end

-- power, torque and curve are without nitrous. engine.torqueData must be up to date.
function M.measure(engine)
  local full = engine.torqueData
  local hasNitrous = engine.nitrousOxideInjection and engine.nitrousOxideInjection.isExisting
  local base = hasNitrous and getDataWithoutNitrous(engine) or full
  local hasCurve, curve = pcall(dynoCurve.fromEngine, base, engine.idleRPM) -- the peaks count more than the curve
  return {
    power = base.maxPower, torque = base.maxTorque,
    nitrousPower = full.maxPower - base.maxPower,
    highestTorque = full.maxTorque, -- including nitrous
    curve = hasCurve and curve or nil -- see dynoCurve.lua
  }
end

return M
