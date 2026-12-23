-- SimpleTune: the settings gear1, gear2 and so on: the own ratio of each forward gear.
-- Responsibility: everything the tuner has to know about them. They are ratios, not shares of
-- the stock one, and belong to one gearbox. A gear that is not set keeps its stock ratio.
--
-- driveline: what the car reports, see lua/vehicle/simpleTune/driveline.lua.

local M = {}

local minShare, maxShare = 0.6, 1.6 -- of the stock ratio
local sameRatio = 0.005 -- the window shows two decimals

local names = {} -- gear -> name of its setting, made once

function M.getName(gear)
  names[gear] = names[gear] or "gear" .. gear
  return names[gear]
end

function M.isGear(name)
  return type(name) == "string" and name:match("^gear%d+$") ~= nil
end

-- The stock ratio of a forward gear, nil if there is none that can be changed.
local function getStock(driveline, gear)
  local ratio = type(driveline) == "table" and type(driveline.gears) == "table" and tonumber(driveline.gears[gear])
  return ratio and ratio > 0 and ratio < math.huge and ratio or nil
end

local function getCount(driveline)
  return type(driveline) == "table" and type(driveline.gears) == "table" and #driveline.gears or 0
end

-- Adds the range of every gear and returns the ranges.
function M.addRanges(ranges, driveline)
  for gear = 1, getCount(driveline) do
    local ratio = getStock(driveline, gear)
    if ratio then ranges[M.getName(gear)] = {min = ratio * minShare, max = ratio * maxShare, stock = ratio} end
  end
  return ranges
end

-- Takes out the ratios that are the stock ones, as stock values are not kept.
function M.dropStock(settings, driveline)
  for gear = 1, getCount(driveline) do
    local name, ratio = M.getName(gear), getStock(driveline, gear)
    if ratio and settings[name] and math.abs(settings[name] - ratio) < sameRatio then settings[name] = nil end
  end
end

-- A copy of the settings with every gear at stock.
function M.without(settings)
  local result = {}
  for name, value in pairs(settings) do
    if not M.isGear(name) then result[name] = value end
  end
  return result
end

function M.isAnySet(settings)
  for name in pairs(settings) do
    if M.isGear(name) then return true end
  end
  return false
end

-- Tells one gearbox from another. Two with the same ratios count as the same.
function M.getKey(driveline)
  local ratios = {}
  for gear = 1, getCount(driveline) do ratios[gear] = string.format("%.4f", getStock(driveline, gear) or 0) end
  return table.concat(ratios, "|")
end

return M
