-- SimpleTune (vehicle side): how the engine is connected to the wheels.
-- Responsibility: describe the gearbox, the driven wheels and the power split.
-- Nothing is changed here, see gearing.lua and powerSplit.lua for that.

local M = {}

local abs = math.abs

local maxMismatch = 0.07 -- different tires front and rear are normal up to about here

function M.isFrontWheel(name)
  return name:sub(1, 1) == "F"
end

-- A range box (high and low range) also counts as a gearbox in the game, so the
-- first one in the list could be the wrong one.
function M.getGearbox()
  local gearbox = powertrain.getDevice("gearbox")
  if gearbox then return gearbox end
  for _, device in pairs(powertrain.getDevicesByCategory("gearbox")) do
    if device.type ~= "rangeBox" then return device end
  end
end

-- Total ratio from the gearbox down to a device, nil if they are not connected.
-- The game's own version fails on devices without a gear ratio.
local function getRatioBelow(gearbox, device)
  local ratio = 1
  while device and device ~= gearbox do
    ratio = ratio * (device.gearRatio or 1)
    device = device.parent
  end
  return device and ratio
end

-- Road speed (m/s) of each driven axle per rad/s of gearbox output.
local function getAxleSpeeds(gearbox)
  local speeds = {}
  for _, device in pairs(powertrain.getDevices()) do
    local ratio = device.wheel and getRatioBelow(gearbox, device)
    if ratio and ratio ~= 0 then
      speeds[M.isFrontWheel(device.wheel.name) and "front" or "rear"] = device.wheel.radius / abs(ratio)
    end
  end
  return speeds
end

local function getDrivenAxles()
  local driven = {}
  for _, wheel in pairs(wheels.wheels) do
    if wheel.isPropulsed then driven[M.isFrontWheel(wheel.name) and "front" or "rear"] = true end
  end
  return driven
end

-- A differential sends the power to whichever side turns more easily, so an output
-- that leads nowhere takes it all.
local function hasLooseOutput(gearbox)
  for _, device in pairs(powertrain.getDevicesByType("differential")) do
    local hasFirst = #powertrain.getChildWheels(device, 1) > 0
    local hasSecond = #powertrain.getChildWheels(device, 2) > 0
    if hasFirst ~= hasSecond and device.mode ~= "locked" and getRatioBelow(gearbox, device) then return true end
  end
  return false
end

local function getTopGearRatio(gearbox)
  if not gearbox.gearRatios then return gearbox.minGearRatio end -- CVT
  return gearbox.gearRatios[gearbox.maxGearIndex]
end

-- The ratios of the forward gears, first gear first. Nil for a CVT.
local function getForwardRatios(gearbox)
  if not gearbox.gearRatios then return nil end
  local ratios = {}
  for gear = 1, gearbox.maxGearIndex do ratios[gear] = gearbox.gearRatios[gear] or 0 end
  return ratios
end

-- Returns a plain table for the GE side. Call it before the gearing is changed.
--   gearCount      nil for a CVT
--   gears          the ratio of each forward gear, nil for a CVT
--   front, rear    true if the engine drives them
--   speedPerRPM    speed in top gear, in m/s per engine RPM
--   hasLooseOutput one side of a differential is not connected to any wheel
--   isMismatched   the front and rear wheels are geared for different speeds
function M.getInfo()
  local driven = getDrivenAxles()
  local info = {front = driven.front, rear = driven.rear}
  local gearbox = M.getGearbox()
  if not gearbox then return info end

  info.hasGearbox = true
  info.hasLooseOutput = hasLooseOutput(gearbox)
  info.gearCount = gearbox.gearRatios and gearbox.maxGearIndex or nil
  info.gears = getForwardRatios(gearbox)
  local speeds, topRatio = getAxleSpeeds(gearbox), getTopGearRatio(gearbox)
  local speed = speeds.rear or speeds.front
  if speed and topRatio and topRatio ~= 0 then
    info.speedPerRPM = speed / abs(topRatio) * math.pi / 30
  end
  if speeds.front and speeds.rear then
    info.isMismatched = abs(speeds.front / speeds.rear - 1) > maxMismatch
  end
  return info
end

local function leadsOnlyTo(device, output, wantsFront)
  local found = false
  for _, wheel in ipairs(powertrain.getChildWheels(device, output)) do
    if M.isFrontWheel(wheel.name) ~= wantsFront then return false end
    found = true
  end
  return found
end

-- The differential between the front and rear wheels, and whether its first output
-- is the rear one. Nil if there is none.
function M.findCenterDifferential()
  for _, device in pairs(powertrain.getDevicesByType("differential")) do
    if leadsOnlyTo(device, 1, false) and leadsOnlyTo(device, 2, true) then return device, true end
    if leadsOnlyTo(device, 1, true) and leadsOnlyTo(device, 2, false) then return device, false end
  end
end

return M
