-- SimpleTune (vehicle side): applies the tuning settings to an electric car.
-- Responsibility: the same job as tuning.lua does for combustion engines, with the
-- same functions, so the rest of the mod doesn't need to know the difference.

local M = {}

local logTag = "simpleTune"

local driveline = require("simpleTune/driveline")
local motors = require("simpleTune/motors")

local isSupported = false
local stockPeaks
local drivelineInfo
local settings -- last settings received
local isPending = false

-- Must run before anything is changed.
function M.init()
  isSupported = motors.init()
  if not isSupported then return end
  stockPeaks = motors.measure()
  local ok, result = pcall(driveline.getInfo)
  drivelineInfo = ok and result or nil
  if not ok then log("W", logTag, "Could not read the drivetrain: " .. tostring(result)) end
end

function M.isSupported() return isSupported end

-- Safety limits on this side too, so that the car doesn't rely on its caller. The GE side
-- (tuner.lua) has the real ranges.
local limits = {power = {0.5, 3}, regen = {0, 2}, rearPower = {0.1, 0.9}}

local function limited(newSettings)
  local clean = shallowcopy(type(newSettings) == "table" and newSettings or {})
  for name, range in pairs(limits) do
    local value = tonumber(clean[name])
    clean[name] = value and value == value and math.min(math.max(value, range[1]), range[2]) or nil
  end
  return clean
end

-- Settings are applied on the next frame, so several changes at once cost nothing extra.
function M.apply(newSettings)
  settings = limited(newSettings)
  isPending = isSupported
end

function M.onReset()
  isPending = isSupported and settings ~= nil
end

-- Returns true when new settings have just been applied.
function M.update()
  if not isPending then return false end
  isPending = false
  local ok, err = pcall(function()
    motors.protect(settings.indestructible == true)
    motors.applyPower(settings.power or 1, settings.regen or 1, settings.rearPower)
  end)
  if not ok then log("E", logTag, "Could not apply the tune: " .. tostring(err)) end
  return ok
end

-- What the motors are like untouched, for the limits of the controls.
function M.getStockInfo()
  if not isSupported then return nil end
  return {
    isElectric = true, motorCount = motors.getCount(),
    power = stockPeaks.power, torque = stockPeaks.torque, nitrousPower = 0, curve = stockPeaks.curve,
    driveline = drivelineInfo, rearPower = motors.getStockRear()
  }
end

function M.getResult()
  local peaks = motors.measure()
  return {power = peaks.power, torque = peaks.torque, nitrousPower = 0, highestTorque = peaks.torque, maxRPM = peaks.highestRPM,
    curve = peaks.curve}
end

return M
