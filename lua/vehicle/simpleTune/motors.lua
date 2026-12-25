-- SimpleTune (vehicle side): the electric motors that drive the wheels.
-- Responsibility: change their power, their braking (regeneration), how the power is
-- shared between front and rear motors, and protect them from damage.

local M = {}

local driveline = require("simpleTune/driveline")
local dynoCurve = require("simpleTune/dynoCurve")

local max = math.max
local rpmToAV = math.pi / 30
local psToWatt = 735.499

-- Every kind of motor damage ends up in one of these functions.
local damageMethods = {"lockUp", "scaleFriction", "scaleOutputTorque", "onBreak"}

local motors    -- list of {device, isFront, stock = {...}}
local stockRear -- share of the power that comes from the rear motors, nil with one axle
local isProtected = false

local function drivesFrontWheels(device)
  local driven = powertrain.getChildWheels(device)
  return #driven > 0 and driveline.isFrontWheel(driven[1].name)
end

local function readStock(device)
  local stock = {
    torqueCurve = device.torqueCurve, regenCurve = device.regenCurve,
    maxWantedRegenTorque = device.maxWantedRegenTorque,
    power = device.torqueData.maxPower, torque = device.torqueData.maxTorque, methods = {}
  }
  for _, name in ipairs(damageMethods) do stock.methods[name] = device[name] end
  return stock
end

-- Must run before anything is changed. Returns false if there is nothing to tune.
function M.init()
  motors, stockRear, isProtected = {}, nil, false
  local frontPower, rearPower = 0, 0
  for _, device in ipairs(powertrain.getAllWheelPropulsionDevices()) do
    if device.type == "electricMotor" and device.torqueCurve and device.torqueData then
      local motor = {device = device, isFront = drivesFrontWheels(device), stock = readStock(device)}
      table.insert(motors, motor)
      if motor.isFront then frontPower = frontPower + motor.stock.power else rearPower = rearPower + motor.stock.power end
    end
  end
  if frontPower > 0 and rearPower > 0 then stockRear = rearPower / (frontPower + rearPower) end
  return #motors > 0
end

-- Share of the power from the rear motors, nil if it can't be changed.
function M.getStockRear() return stockRear end

function M.getCount() return #motors end

-- Scales what reaches the wheels. The motor's own friction stays the same.
local function scaleCurve(device, curve, factor)
  if factor == 1 then return curve end
  local scaled = {}
  for rpm, torque in pairs(curve) do
    if type(rpm) == "number" then
      local useful = torque - device.friction - device.dynamicFriction * rpm * rpmToAV
      scaled[rpm] = torque + (factor - 1) * max(useful, 0)
    else
      scaled[rpm] = torque
    end
  end
  return scaled
end

local function scaleAll(curve, factor)
  if factor == 1 then return curve end
  local scaled = {}
  for key, value in pairs(curve) do scaled[key] = type(value) == "number" and value * factor or value end
  return scaled
end

-- How much of the power setting a motor gets when power is moved between the axles.
local function getSplitFactor(motor, rearShare)
  if not stockRear or not rearShare then return 1 end
  if motor.isFront then return (1 - rearShare) / (1 - stockRear) end
  return rearShare / stockRear
end

-- power and regen: 1 is stock. rearShare: 0 to 1, nil for stock.
function M.applyPower(power, regen, rearShare)
  for _, motor in ipairs(motors) do
    local device, stock = motor.device, motor.stock
    device.torqueCurve = scaleCurve(device, stock.torqueCurve, power * getSplitFactor(motor, rearShare))
    device.regenCurve = scaleAll(stock.regenCurve, regen)
    device.maxWantedRegenTorque = stock.maxWantedRegenTorque * regen
    device.torqueData = device:getTorqueData()
    device.maxPower, device.maxTorque = device.torqueData.maxPower, device.torqueData.maxTorque
    device.maxPowerThrottleMap = device.torqueData.maxPower * psToWatt
    device:sendTorqueData(device.torqueData) -- refreshes the game's torque curve app
  end
end

-- Damage from before is not repaired; a vehicle reset does that. Switching off only puts a method
-- back if ours is still in place, so that another mod's change is not undone (see durability.lua).
function M.protect(enabled)
  if enabled == isProtected then return end
  isProtected = enabled
  for _, motor in ipairs(motors) do
    local device, methods = motor.device, motor.stock.methods
    for name in pairs(methods) do
      if enabled then
        if device[name] ~= nop then methods[name] = device[name] end
        device[name] = nop
      elseif device[name] == nop then
        device[name] = methods[name]
      end
    end
  end
end

-- Peak figures of all motors together: {power, torque, highestRPM, curve}.
function M.measure()
  local result, dataList = {power = 0, torque = 0, highestRPM = 0}, {}
  for _, motor in ipairs(motors) do
    local data = motor.device.torqueData
    table.insert(dataList, data)
    result.power, result.torque = result.power + data.maxPower, result.torque + data.maxTorque
    result.highestRPM = max(result.highestRPM, motor.device.maxRPM or 0)
  end
  local hasCurve, curve = pcall(dynoCurve.fromMotors, dataList) -- the peaks count more than the curve
  if hasCurve and curve then
    -- Different motors have their peaks at different speeds, so the sum of the peaks is never reached.
    result.curve, result.power, result.torque = curve, dynoCurve.getPeaks(curve)
  end
  return result
end

return M
