-- SimpleTune (vehicle side): best upshift speed per gear for full acceleration.
-- Responsibility: find, from the engine's torque curve, the revs at which the next gear
-- gives more wheel torque than the current one. The real 8HP is calibrated to its
-- engine; a swap gearbox has to work this out for whatever engine it sits behind.

local M = {}

local min, max, floor = math.min, math.max, math.floor
local avToRPM, rpmToAV = 30 / math.pi, math.pi / 30
local stepRPM = 50
local refreshSeconds = 3 -- the torque curve and the rev limit can be tuned while driving

local engine, gearbox, params
local best = {}     -- gear -> angular velocity to shift up at
local madeFor       -- the rev limit (rad/s) the table was made for
local age = math.huge

local function getCurve()
  local data = engine.torqueData
  local curves = data and data.curves
  local final = curves and curves[data.finalCurveName]
  return final and final.torque
end

local function torqueAt(curve, rpm)
  return tonumber(curve[floor(rpm)]) or 0
end

local function findBest(curve, ratio, nextRatio, limitRPM)
  for rpm = 1000, limitRPM - stepRPM, stepRPM do
    local nextRPM = rpm * nextRatio / ratio
    if torqueAt(curve, rpm) * ratio < torqueAt(curve, nextRPM) * nextRatio then return rpm end
  end
  return limitRPM
end

local function rebuild()
  best, madeFor, age = {}, engine.maxAV, 0
  local limitRPM = engine.maxAV * avToRPM * params.limitShare
  local ok, curve = pcall(getCurve)
  for gear = 1, gearbox.maxGearIndex - 1 do
    local ratio, nextRatio = gearbox.gearRatios[gear], gearbox.gearRatios[gear + 1]
    local rpm = limitRPM
    if ok and type(curve) == "table" and ratio and nextRatio and ratio > 0 and nextRatio > 0 then
      rpm = findBest(curve, ratio, nextRatio, limitRPM)
    end
    -- Never so early that the next gear falls back into the bottom of the rev range.
    best[gear] = max(min(rpm, limitRPM), limitRPM * 0.75) * rpmToAV
  end
end

function M.init(engineDevice, gearboxDevice, paramTable)
  engine, gearbox, params = engineDevice, gearboxDevice, paramTable
  best, madeFor, age = {}, nil, math.huge
end

function M.update(dt)
  age = age + dt
  if madeFor ~= engine.maxAV or age > refreshSeconds then rebuild() end
end

-- Angular velocity (rad/s) to shift up from this gear at full pedal.
function M.get(gear)
  return best[gear] or engine.maxAV * params.limitShare
end

return M
