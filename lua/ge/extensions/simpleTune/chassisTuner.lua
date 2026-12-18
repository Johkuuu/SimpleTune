-- SimpleTune: suspension and brake settings (sliders on the Suspension & Brakes tab).
-- What they do is up to lua/vehicle/simpleTune/suspension.lua and brakes.lua.
--
-- Settings, 1 = stock: stiffness, damping, antiRoll (each with Front and Rear),
-- brakeForce, handbrake. heightFront, heightRear: meters, 0 = stock.
-- brakeBias: the front wheels' share of the braking, from 0 to 1.

local liveTuner = require("simpleTune/liveTuner")

local axleRanges = {
  stiffness = {min = 0.5, max = 2.5, stock = 1},
  damping = {min = 0.5, max = 2, stock = 1},
  antiRoll = {min = 0, max = 3, stock = 1},
  height = {min = -0.06, max = 0.1, stock = 0}
}
local brakeRanges = {
  brakeForce = {min = 0.5, max = 2, stock = 1},
  handbrake = {min = 0.5, max = 3, stock = 1}
}
local minBrakeBias, maxBrakeBias = 0.2, 0.95

-- info: see getInfo in lua/vehicle/simpleTune/chassis.lua
local function getRanges(info)
  local ranges = {}
  for axle, name in pairs({front = "Front", rear = "Rear"}) do
    for setting, range in pairs(axleRanges) do
      if info[axle] and info[axle][setting] then ranges[setting .. name] = range end
    end
  end
  for setting, range in pairs(brakeRanges) do
    if info[setting] then ranges[setting] = range end
  end
  if info.brakeBias then
    ranges.brakeBias = {
      min = math.min(minBrakeBias, info.brakeBias), max = math.max(maxBrakeBias, info.brakeBias), stock = info.brakeBias
    }
  end
  return ranges
end

-- Other brakes can have another balance, so the old setting would mean something else.
local function onNewInfo(tune, info)
  if tune.info.brakeBias ~= info.brakeBias then tune.settings.brakeBias = nil end
end

local M = liveTuner.new({
  infoKey = "chassis", getRanges = getRanges, onNewInfo = onNewInfo,
  send = function(settings) simpleTune_bridge.applyChassis(settings) end
})

M.dependencies = {"simpleTune_bridge"}

return M
