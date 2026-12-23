-- SimpleTune (vehicle side): what the Live Data page shows.
-- Responsibility: read the engine's or motors' current output, temperatures and fuel
-- a few times per second, smoothed so that the gauges don't flicker. Only reads; it
-- changes nothing on the car.

local M = {}

local dynoRun = require("simpleTune/dynoRun")
local launchControl = require("simpleTune/launchControl")

local hpPerWatt = 1 / 745.7 -- mechanical horsepower (bhp), as the rest of the mod uses
local smoothing = 0.4 -- share of the way to the new value per update

local engine      -- the combustion engine, nil on electric cars
local motors = {} -- the electric motors that drive the wheels
local smoothed = {} -- value name -> last smoothed value
local data = {} -- reused for every update

local function smooth(key, value)
  if type(value) ~= "number" or value ~= value then return nil end
  local last = smoothed[key] or value
  last = last + (value - last) * smoothing
  smoothed[key] = last
  return last
end

local function number(value)
  return type(value) == "number" and value == value and value or nil
end

-- device: the engine found by simpleTuneVlua. Must run again after every rebuild.
function M.init(device)
  engine = nil
  table.clear(motors)
  table.clear(smoothed)
  if device and device.type == "electricMotor" then
    for _, motor in ipairs(powertrain.getAllWheelPropulsionDevices()) do
      if motor.type == "electricMotor" then table.insert(motors, motor) end
    end
  else
    engine = device
  end
  dynoRun.init(engine, motors)
end

local function readEngine()
  data.launch = launchControl.getState()
  local torque = number(engine.combustionTorque) or 0
  data.torque = smooth("torque", torque)
  data.power = smooth("power", torque * (number(engine.outputAV1) or 0) * hpPerWatt)
  data.throttle = smooth("throttle", number(engine.throttle) or electrics.values.throttle)
  data.load = smooth("load", engine.engineLoad)
  local thermals = engine.thermals
  if type(thermals) == "table" then
    data.coolantTemp = number(thermals.coolantTemperature) -- nil on air-cooled engines
    data.oilTemp = number(thermals.oilTemperature)
    data.exhaustTemp = number(thermals.exhaustTemperature)
  end
end

-- Several motors add up: the power and torque are those of all of them together.
local function readMotors()
  local torque, power = 0, 0
  for _, motor in ipairs(motors) do
    local motorTorque = number(motor.outputTorque1) or 0
    torque = torque + motorTorque
    power = power + motorTorque * (number(motor.outputAV1) or 0) * hpPerWatt
  end
  data.torque = smooth("torque", torque)
  data.power = smooth("power", power)
  data.throttle = smooth("throttle", electrics.values.throttle)
end

-- Returns the values for the GE side, see simpleTune/ui/liveDataTab.lua. The table is
-- reused, so it is only valid until the next call.
function M.read(isBroken)
  table.clear(data)
  local values = electrics.values
  data.rpm = number(values.rpm) or 0
  data.boost = number(values.boost) or 0
  data.boostMax = number(values.boostMax) or 0
  data.fuel = number(values.fuel)
  data.isBroken = isBroken
  if engine then
    readEngine()
  elseif #motors > 0 then
    readMotors()
  end
  data.run = dynoRun.get() -- see dynoRun.lua
  return data
end

return M
