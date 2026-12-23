-- SimpleTune (vehicle side): the torque curve behind the Dyno page.
-- Responsibility: pick a few points out of the game's own torque data, which has one for
-- every single RPM, so that the curve is small enough to send with the peak figures.

local M = {}

local floor, max = math.floor, math.max
local mostSteps, stepUnit = 110, 25
local hpPerNmRPM = 0.0001404345295653085 -- the game's own factor, mechanical horsepower (bhp)

-- The steps of a curve that ends at lastRPM are a round number of RPM.
local function getStep(lastRPM)
  return max(1, math.ceil(lastRPM / mostSteps / stepUnit)) * stepUnit
end

-- getTorque(rpm) returns the torque in Nm at whole RPM, or nil. The two peaks are points of
-- the curve as well, so that it reaches the same figures as the rest of the window.
-- Returns {rpm = {...}, torque = {...}}, or nil without a usable curve.
local function pick(getTorque, firstRPM, lastRPM)
  local torquePeak, powerPeak, highestTorque, highestPower = nil, nil, 0, 0
  for rpm = firstRPM, lastRPM do
    local torque = getTorque(rpm) or 0
    if torque > highestTorque then torquePeak, highestTorque = rpm, torque end
    if torque * rpm > highestPower then powerPeak, highestPower = rpm, torque * rpm end
  end
  if not powerPeak then return nil end

  local step = getStep(lastRPM)
  local points = {[firstRPM] = true, [lastRPM] = true, [torquePeak] = true, [powerPeak] = true}
  for rpm = math.ceil(firstRPM / step) * step, lastRPM, step do points[rpm] = true end
  local curve = {rpm = {}, torque = {}}
  for rpm in pairs(points) do table.insert(curve.rpm, rpm) end
  table.sort(curve.rpm)
  for i, rpm in ipairs(curve.rpm) do
    local torque = getTorque(rpm) or 0
    curve.torque[i] = torque > 0 and floor(torque * 100 + 0.5) / 100 or 0 -- also 0 for "not a number"
  end
  return curve
end

-- torqueData: what the game's getTorqueData returns. Its first curve is the one with
-- everything that is fitted. The game stores the torque of an RPM one place further.
local function findCurve(torqueData)
  local curve = torqueData.curves and torqueData.curves[1]
  return curve and curve.torque
end

local function getLastRPM(torque)
  local last = 0
  for index in pairs(torque) do last = max(last, index - 1) end
  return last
end

-- An engine never runs below its idle speed under load, so the curve starts there.
function M.fromEngine(torqueData, idleRPM)
  local torque = findCurve(torqueData)
  if not torque then return nil end
  local last = getLastRPM(torque)
  local first = floor(max(tonumber(idleRPM) or 0, 0))
  if first >= last then first = 0 end
  return pick(function(rpm) return torque[rpm + 1] end, first, last)
end

-- The highest power (bhp) and torque (Nm) of a curve.
function M.getPeaks(curve)
  local power, highest = 0, 0
  for i, torque in ipairs(curve.torque) do
    power, highest = max(power, torque * curve.rpm[i] * hpPerNmRPM), max(highest, torque)
  end
  return power, highest
end

-- Several motors are added up at the same motor speed.
-- list: the torque data of each motor.
function M.fromMotors(list)
  local torques, last = {}, 0
  for _, torqueData in ipairs(list) do
    local torque = findCurve(torqueData)
    if torque then
      table.insert(torques, torque)
      last = max(last, getLastRPM(torque))
    end
  end
  return pick(function(rpm)
    local sum = 0
    for _, torque in ipairs(torques) do sum = sum + max(torque[rpm + 1] or 0, 0) end
    return sum
  end, 0, last)
end

return M
