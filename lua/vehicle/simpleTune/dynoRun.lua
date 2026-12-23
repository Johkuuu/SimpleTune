-- SimpleTune (vehicle side): what the engine really makes at full throttle, for the Dyno page.
-- Responsibility: note the revs and the torque of every frame at full throttle until they are
-- sent with the live data. Only reads; it changes nothing on the car.

local M = {}

local fullThrottle = 0.995 -- traction control and drive modes take throttle away, and then the curve is not reached
local mostNumbers = 60 -- in one update, in case nobody takes them
local rpmPerAV = 30 / math.pi

local engine -- the combustion engine, nil on electric cars
local motors = {} -- the electric motors that drive the wheels
local points = {} -- rpm, torque, rpm, torque...; reused for every update

function M.init(newEngine, newMotors)
  engine, motors = newEngine, newMotors
  table.clear(points)
end

-- The torque after friction, the same as in the curve. Nil while the ignition is cut, as
-- during a gear change or at the rev limiter.
local function readEngine()
  if (engine.throttle or 0) < fullThrottle or (engine.ignitionCutTime or 0) > 0 then return nil end
  return engine.outputAV1 * rpmPerAV, engine.combustionTorque
end

-- All motors together, at the average of their speeds.
local function readMotors()
  local speed, torque = 0, 0
  for _, motor in ipairs(motors) do
    if (motor.throttle or 0) < fullThrottle then return nil end
    speed, torque = speed + motor.outputAV1, torque + motor.outputTorque1
  end
  return speed / #motors * rpmPerAV, torque
end

-- Call on every frame while the live data is wanted.
function M.sample()
  if #points >= mostNumbers then return end
  local rpm, torque
  if engine then rpm, torque = readEngine() elseif #motors > 0 then rpm, torque = readMotors() end
  if not rpm or not torque or not (rpm > 0 and torque > 0) then return end -- also "not a number"
  points[#points + 1] = math.floor(rpm + 0.5)
  points[#points + 1] = math.floor(torque * 10 + 0.5) / 10
end

-- The points since clear(), nil if there are none. The list is reused.
function M.get()
  return points[1] and points or nil
end

function M.clear()
  table.clear(points)
end

return M
