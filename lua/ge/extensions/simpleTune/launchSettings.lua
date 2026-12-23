-- SimpleTune: the settings of the Launch & Boost page.
-- Responsibility: everything the tuner has to know about them:
--   launch                    true: launch control is on
--   launchRPM                 the revs it holds, nil for the car's own suggestion
--   boostGear1, boostGear2... how much of the turbo boost a gear gets, 0 to 1. Nil is all of it
--
-- stock: what the car reports, see lua/vehicle/simpleTune/tuning.lua.

local M = {}

local sameShare = 0.005 -- the window shows whole percents

local names = {} -- gear -> name of its setting, made once

function M.getBoostName(gear)
  names[gear] = names[gear] or "boostGear" .. gear
  return names[gear]
end

local function isBoost(name)
  return type(name) == "string" and name:match("^boostGear%d+$") ~= nil
end

function M.isOne(name)
  return name == "launch" or name == "launchRPM" or isBoost(name)
end

local function getNumber(source, name)
  local value = type(source) == "table" and tonumber(source[name])
  return value and value > 0 and value < math.huge and value or nil
end

-- Gears whose boost can be set: none without a turbo or with a stepless gearbox.
local function getGearCount(stock)
  local turbo, driveline = type(stock.boost) == "table" and stock.boost.turbo, stock.driveline
  if type(turbo) ~= "table" or not turbo.isPerGear then return 0 end
  return type(driveline) == "table" and type(driveline.gears) == "table" and #driveline.gears or 0
end

-- Adds the ranges of these settings and returns the ranges. The revs may go as high as the
-- rev limit can be set; the limiter itself always stops at the lower of the two.
function M.addRanges(ranges, stock)
  local lowest, suggested = getNumber(stock.launch, "min"), getNumber(stock.launch, "stock")
  if lowest and suggested and ranges.revLimit then
    ranges.launchRPM = {min = lowest, max = math.max(ranges.revLimit.max, lowest), stock = suggested}
  end
  for gear = 1, getGearCount(stock) do ranges[M.getBoostName(gear)] = {min = 0, max = 1, stock = 1} end
  return ranges
end

-- Takes over the switch and leaves out what is not needed: a gear with all of the boost, and
-- launch control on a car that can't have it.
function M.finish(clean, settings, ranges)
  clean.launch = settings.launch == true and ranges.launchRPM ~= nil or nil
  for name, value in pairs(clean) do
    if isBoost(name) and value > 1 - sameShare then clean[name] = nil end
  end
end

-- A copy of the settings without those of the page.
function M.without(settings)
  local result = {}
  for name, value in pairs(settings) do
    if not M.isOne(name) then result[name] = value end
  end
  return result
end

function M.isAnySet(settings)
  for name in pairs(settings) do
    if M.isOne(name) then return true end
  end
  return false
end

function M.isAnyBoostSet(settings)
  for name in pairs(settings) do
    if isBoost(name) then return true end
  end
  return false
end

return M
