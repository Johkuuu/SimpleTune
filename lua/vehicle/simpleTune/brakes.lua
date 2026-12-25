-- SimpleTune (vehicle side): brake force, front/rear balance and handbrake.
-- Responsibility: change them while driving.

local M = {}

local driveline = require("simpleTune/driveline")

M.limits = {brakeForce = {0, 10}, handbrake = {0, 10}, brakeBias = {0, 1}} -- see settingLimits.lua

local frontTorque, rearTorque, handbrakeTorque -- Nm, stock values of all wheels together

-- Must run before anything is changed.
function M.init()
  frontTorque, rearTorque, handbrakeTorque = 0, 0, 0
  for _, wheel in pairs(wheels.wheels) do
    local torque = wheel.initialBrakeTorque or 0
    if driveline.isFrontWheel(wheel.name) then frontTorque = frontTorque + torque else rearTorque = rearTorque + torque end
    handbrakeTorque = handbrakeTorque + (wheel.initialParkingTorque or 0)
  end
end

-- Returns which settings the vehicle has. brakeBias is the stock share of the front brakes.
function M.getInfo()
  if not frontTorque then return {} end
  local total = frontTorque + rearTorque
  return {
    brakeForce = total > 0, handbrake = handbrakeTorque > 0,
    brakeBias = frontTorque > 0 and rearTorque > 0 and frontTorque / total or nil
  }
end

local function getAxleFactors(settings)
  local force = settings.brakeForce or 1
  local stockBias = M.getInfo().brakeBias
  if not stockBias or not settings.brakeBias then return force, force end
  return force * settings.brakeBias / stockBias, force * (1 - settings.brakeBias) / (1 - stockBias)
end

-- settings: see simpleTune/chassisTuner.lua on the GE side
function M.apply(settings)
  local front, rear = getAxleFactors(settings)
  for _, wheel in pairs(wheels.wheels) do
    local factor = driveline.isFrontWheel(wheel.name) and front or rear
    wheel.brakeTorque = (wheel.initialBrakeTorque or 0) * factor
    wheel.parkingTorque = (wheel.initialParkingTorque or 0) * (settings.handbrake or 1)
  end
end

return M
