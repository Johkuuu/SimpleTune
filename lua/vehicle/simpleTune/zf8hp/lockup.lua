-- SimpleTune (vehicle side): the 8HP's torque converter lock-up clutch.
-- Responsibility: open, slip or lock the converter. The 8HP locks it very early, in
-- every forward gear and soon after pulling away, so it drives almost like a gearbox
-- with a clutch. The game's torque converter reads the result from electrics.

local M = {}

local min, max = math.min, math.max
local avToRPM = 30 / math.pi

local engine, gearbox, params, smoother
local isLocked = false

function M.init(engineDevice, gearboxDevice, paramTable)
  engine, gearbox, params = engineDevice, gearboxDevice, paramTable
  -- The game's smoother takes the rate towards zero first, then the rate away from it.
  smoother = newTemporalSmoothing(params.lockup.rateOut, params.lockup.rateIn)
  isLocked = false
  electrics.values.lockupClutchRatio = 0
end

-- Output shaft speed (rpm) at which the converter locks, for this pedal.
local function lockSpeed(pedal)
  local points = params.lockup.pedalPoints
  if pedal <= points[1][1] then return points[1][2] end
  for i = 2, #points do
    local a, b = points[i - 1], points[i]
    if pedal <= b[1] then return a[2] + (b[2] - a[2]) * (pedal - a[1]) / (b[1] - a[1]) end
  end
  return points[#points][2]
end

local function target(mode, pedal, brake, isShifting)
  local p = params.lockup
  if gearbox.gearIndex < 1 or gearbox.mode ~= "drive" then return 0 end
  -- Keep the engine running: open when it gets near idle, and at once when the car
  -- rolls against the gear (after a spin), which would turn the engine backwards.
  local outRPM = (gearbox.outputAV1 or 0) * avToRPM
  if outRPM <= 0 or engine.outputAV1 < (engine.idleAV or 0) * p.openIdle then
    isLocked = false
    smoother:set(0)
    return 0
  end
  if brake > 0.2 and outRPM < p.brakeOpenRPM then return 0 end

  if mode ~= "D" then pedal = min(pedal, p.sportPedal) end
  local lockRPM = lockSpeed(pedal)
  local slipRPM = lockRPM * p.slipShare
  if outRPM >= lockRPM then
    isLocked = true
  elseif outRPM < slipRPM * p.unlockShare then
    isLocked = false
  end
  local amount = isLocked and 1 or (outRPM >= slipRPM and p.slipAmount or 0)
  if isShifting then amount = amount * (p.duringShift[mode] or p.duringShift.D) end
  return amount
end

-- mode: "D", "S" or "M" (R, N and P use the D values; they never lock).
function M.update(dt, mode, pedal, brake, isShifting)
  local value = smoother:get(target(mode, pedal, brake, isShifting), dt)
  electrics.values.lockupClutchRatio = max(min(value, 1), 0)
end

function M.get()
  return electrics.values.lockupClutchRatio or 0
end

return M
