-- SimpleTune (vehicle side): carries out the 8HP's shifts.
-- Responsibility: split a jump of several gears into the direct shifts the gearbox can
-- make, wait for the clutch to fill, change the ratio over the shift time, and take
-- engine torque away (upshift) or blip the throttle (downshift) while it does.

local M = {}

local min, max, abs = math.min, math.max, math.abs

local engine, gearbox, params
local directUp = {} -- gear -> list of higher gears it can reach in one shift
local state = {phase = "idle", step = 0, timer = 0, isUp = false, mode = "D", pedal = 0, kind = "auto"}

function M.init(engineDevice, gearboxDevice, paramTable)
  engine, gearbox, params = engineDevice, gearboxDevice, paramTable
  directUp = {}
  for from, targets in pairs(params.directDown) do
    for _, to in ipairs(targets) do
      directUp[to] = directUp[to] or {}
      table.insert(directUp[to], from)
    end
  end
  state.phase, state.step, state.timer = "idle", 0, 0
end

-- The next gear on the way from one gear to another.
local function nextStep(from, to)
  if abs(to - from) <= 1 then return to end
  local best = from + (to > from and 1 or -1)
  local options = to < from and params.directDown[from] or directUp[from] or {}
  for _, gear in ipairs(options) do
    if to < from and gear >= to and gear < best then best = gear end
    if to > from and gear <= to and gear > best then best = gear end
  end
  return best
end
M.nextStep = nextStep

local function shiftTime(isUp, mode, pedal)
  local times = isUp and params.upshiftTime or params.downshiftTime
  local time = times[mode] or times.D
  if type(time) == "table" then
    time = time[1] + (time[2] - time[1]) * min(max(pedal, 0), 1)
  end
  return time
end

function M.isBusy()
  return state.phase ~= "idle" or gearbox.isShifting
end

-- Starts a shift towards target. mode: "D", "S" or "M". Returns false while busy.
function M.request(target, mode, pedal)
  if M.isBusy() or target == gearbox.gearIndex then return false end
  state.step = nextStep(gearbox.gearIndex, target)
  state.isUp = state.step > gearbox.gearIndex
  state.mode, state.pedal = mode, pedal
  state.phase, state.timer = "fill", params.fillTime[mode] or params.fillTime.D
  return true
end

-- Puts a gear in at once, without a shift, e.g. when D or R is selected.
function M.engage(gear)
  state.phase, state.timer = "idle", 0
  gearbox:setGearIndex(gear, 0)
end

-- Call every frame. Returns the gear being shifted to, or nil.
function M.update(dt)
  if state.phase == "fill" then
    state.timer = state.timer - dt
    if state.timer <= 0 then
      gearbox:setGearIndex(state.step, shiftTime(state.isUp, state.mode, state.pedal))
      state.phase = "ratio"
    end
  elseif state.phase == "ratio" and not gearbox.isShifting then
    state.phase = "idle"
  end
  return state.phase ~= "idle" and state.step or nil
end

-- The throttle the engine gets while a shift runs.
function M.adjustThrottle(throttle)
  if state.phase ~= "ratio" or not gearbox.isShifting then return throttle end
  if state.isUp then
    if throttle > 0.1 then return throttle * (1 - (params.torqueReduction[state.mode] or 0)) end
    return throttle
  end
  -- Coasting downshift in S or M: bring the engine up to the speed of the new gear.
  if state.mode ~= "D" and throttle < params.blipThrottle then
    local targetAV = abs(gearbox.outputAV1 * (gearbox.gearRatios[state.step] or 0))
    if engine.outputAV1 < targetAV * 0.97 then return params.blipThrottle end
  end
  return throttle
end

function M.isShiftingUp() return state.phase ~= "idle" and state.isUp end

return M
