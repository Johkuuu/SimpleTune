-- SimpleTune (vehicle side): peak output figures for the player.
-- Nitrous only works while it is armed, so its share is reported separately.

local M = {}

local function getDataWithoutNitrous(engine)
  local nitrous = engine.nitrousOxideInjection
  nitrous.isExisting = false -- only for this one calculation
  local ok, data = pcall(engine.getTorqueData, engine)
  nitrous.isExisting = true
  if not ok then error(data) end
  return data
end

-- power and torque are without nitrous. engine.torqueData must be up to date.
function M.measure(engine)
  local full = engine.torqueData
  local hasNitrous = engine.nitrousOxideInjection and engine.nitrousOxideInjection.isExisting
  local base = hasNitrous and getDataWithoutNitrous(engine) or full
  return {
    power = base.maxPower, torque = base.maxTorque,
    nitrousPower = full.maxPower - base.maxPower,
    highestTorque = full.maxTorque -- including nitrous
  }
end

return M
