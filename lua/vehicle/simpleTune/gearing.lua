-- SimpleTune (vehicle side): the ratios of the gearbox.
-- Responsibility: make all gears longer or shorter by the same amount, which has the same
-- effect as another final drive and works with every type of gearbox, and give single
-- forward gears a ratio of their own.

local M = {}

local driveline = require("simpleTune/driveline")
local upvalues = require("simpleTune/upvalues")

-- The ratios a gearbox uses right now, and the field with the gear each belongs to. It
-- only reads its gear table again on a shift.
local currentFields = {gearRatio = "gearIndex", desiredGearRatio = "gearIndex", gearRatio1 = "gearIndex1", gearRatio2 = "gearIndex2"}
local limitFields = {"minGearRatio", "maxGearRatio"}
local minOwn, maxOwn = 0.5, 2 -- an own ratio as a share of the stock one; the GE side has the real, narrower range

local gearbox
local stock      -- {limits = {field = ratio}, gears = {gear = ratio}, steps = {ratio, ...}}
local overall    -- factor for all gears: 1 is stock, lower is longer
local ownFactors -- gear -> factor of a gear with a ratio of its own

-- The fixed ratios a stepless gearbox uses in its sport mode: the game's own list, which it makes
-- again on every reset. Nil if it has none.
local function findSteps(device)
  if device.type ~= "cvtGearbox" or not controller.mainController then return nil end
  local logic = upvalues.find(controller.mainController.sendTorqueData, "controlLogicModule")
  local handling = type(logic) == "table" and upvalues.find(logic.init, "cvtHandling")
  local ratios = type(handling) == "table" and handling.fixedGearRatios
  return type(ratios) == "table" and ratios or nil
end

function M.init()
  gearbox, overall, ownFactors = nil, 1, {}
  local device = driveline.getGearbox()
  if not device then return end
  stock = {limits = {}, gears = shallowcopy(device.gearRatios or {}), steps = shallowcopy(findSteps(device) or {})}
  for _, field in ipairs(limitFields) do stock.limits[field] = device[field] end
  gearbox = device
end

-- settings: gear1, gear2 and so on are ratios. Only forward gears can have one.
local function readOwnFactors(settings)
  local factors = {}
  for gear, ratio in pairs(stock.gears) do
    local own = gear > 0 and ratio > 0 and tonumber(settings["gear" .. gear])
    if own and own == own then factors[gear] = math.min(math.max(own / ratio, minOwn), maxOwn) end
  end
  return factors
end

local function isSame(factors)
  for gear in pairs(stock.gears) do
    if factors[gear] ~= ownFactors[gear] then return false end
  end
  return true
end

local function setGears(ratios)
  for gear, ratio in pairs(ratios or {}) do
    if ratio ~= 0 and stock.gears[gear] then -- 0 is neutral or a broken gear
      ratios[gear] = stock.gears[gear] * overall * (ownFactors[gear] or 1)
    end
  end
end

local function setSteps()
  if #stock.steps == 0 then return end
  local steps = findSteps(gearbox) or {}
  for i, ratio in ipairs(stock.steps) do steps[i] = ratio * overall end
end

-- The shortest and the longest gear. A gearbox without fixed gears only has these two.
local function setLimits()
  if next(ownFactors) == nil then
    for field, ratio in pairs(stock.limits) do gearbox[field] = ratio * overall end
    return
  end
  local lowest, highest = math.huge, 0
  for gear, ratio in pairs(stock.gears) do
    if ratio ~= 0 then
      local size = math.abs(ratio) * overall * (ownFactors[gear] or 1)
      lowest, highest = math.min(lowest, size), math.max(highest, size)
    end
  end
  gearbox.minGearRatio, gearbox.maxGearRatio = lowest, highest
end

-- What the gearbox uses at this moment follows a change of the settings. It is changed by the same share
-- and not read from the table, as it can lie between two gears in the middle of a shift.
local function changeCurrent(newOverall, newFactors)
  for field, indexField in pairs(currentFields) do
    local gear = gearbox[indexField]
    if gearbox[field] then
      local change = newOverall / overall
      if gear then change = change * (newFactors[gear] or 1) / (ownFactors[gear] or 1) end
      gearbox[field] = gearbox[field] * change
    end
  end
end

-- settings.gearing: 1 is stock, 1.2 is 20% more speed at the same revs. A tuned gearbox gets its
-- ratios every time, in case something else has put its own ones back. A stock one is left alone.
function M.apply(settings)
  if not gearbox then return end
  local newOverall, newFactors = 1 / (settings.gearing or 1), readOwnFactors(settings)
  local isChanged = newOverall ~= overall or not isSame(newFactors)
  if isChanged then changeCurrent(newOverall, newFactors) end
  overall, ownFactors = newOverall, newFactors
  setSteps()
  if not isChanged and overall == 1 and next(ownFactors) == nil then return end
  setGears(gearbox.gearRatios)
  setGears(gearbox.initialGearRatios) -- manual gearboxes go back to these on a reset
  setLimits()
  if isChanged then powertrain.calculateTreeInertia() end
end

-- The step from a forward gear to the next one: how much of the revs is left after shifting
-- up, and that number compared to stock (below 1: the revs fall further). Nil if there is
-- no next gear or neither of the two has a ratio of its own.
function M.getStep(gear)
  if not gearbox or not (ownFactors[gear] or ownFactors[gear + 1]) then return nil end
  local ratio, nextRatio = stock.gears[gear], stock.gears[gear + 1]
  if not ratio or not nextRatio or ratio <= 0 or nextRatio <= 0 then return nil end
  local change = (ownFactors[gear + 1] or 1) / (ownFactors[gear] or 1)
  return nextRatio / ratio * change, change
end

return M
