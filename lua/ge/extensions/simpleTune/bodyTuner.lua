-- SimpleTune: weight and aero settings (sliders on the Weight & Aero tab).
-- What they do is up to lua/vehicle/simpleTune/weight.lua and aero.lua.
--
-- Settings: weight (1 = stock, only the body without the wheels), balance (share of the
-- weight moved to the front wheels, 0.05 = 5 points), drag (1 = stock),
-- downforceFront, downforceRear (kg at 160 km/h).

local liveTuner = require("simpleTune/liveTuner")

local minWeight, maxWeight = 0.6, 1.5
local maxBalance = 0.1
local balanceStep = 0.01
local dragRange = {min = 0.5, max = 2, stock = 1}
local maxDownforcePerWeight = 0.25 -- per axle; a race car makes about half its weight in total
local usualMass = 1500 -- kg, for a car that doesn't say what it weighs

-- Weight can only move as far as nodes can get lighter, so a lightened body has less
-- to move and a body at its lightest has nothing.
local function getBalanceRange(weight, lightest, setting)
  local current = math.min(math.max(tonumber(setting) or 1, lightest), maxWeight)
  local share = lightest < 1 and math.min((current - lightest) / (1 - lightest), 1) or 1
  local function limit(reach)
    return math.min(math.floor(math.abs(reach or 0) * share / balanceStep) * balanceStep, maxBalance)
  end
  return {min = -limit(weight.balanceMin), max = limit(weight.balanceMax), stock = 0}
end

-- info: see getInfo in lua/vehicle/simpleTune/body.lua
local function getRanges(info, settings)
  local ranges, weight, aero = {}, info.weight, info.aero or {}
  if weight then
    -- Some cars can't lose that much without their physics becoming unstable.
    local lightest = math.ceil(math.max(minWeight, weight.minWeight or 1) * 100) / 100
    ranges.weight = {min = lightest, max = maxWeight, stock = 1}
    if weight.frontShare then ranges.balance = getBalanceRange(weight, lightest, settings.weight) end
  end
  if aero.drag then ranges.drag = dragRange end
  local mass = weight and (tonumber(weight.body) or 0) + (tonumber(weight.wheels) or 0) or 0
  if not (mass > 0 and mass < math.huge) then mass = usualMass end
  local downforce = {min = 0, max = math.floor(mass * maxDownforcePerWeight / 10 + 0.5) * 10, stock = 0}
  if aero.front then ranges.downforceFront = downforce end
  if aero.rear then ranges.downforceRear = downforce end
  return ranges
end

local M = liveTuner.new({
  infoKey = "body", getRanges = getRanges,
  send = function(settings) simpleTune_bridge.applyBody(settings) end
})

M.dependencies = {"simpleTune_bridge"}

return M
