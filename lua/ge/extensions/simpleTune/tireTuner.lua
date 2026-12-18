-- SimpleTune: grip and tire pressure settings (sliders on the Tires & Grip tab).
-- What they do to the tires is up to lua/vehicle/simpleTune/tires.lua.
--
-- Settings: gripFront, gripRear (1 = stock), pressureFront, pressureRear (PSI).

local liveTuner = require("simpleTune/liveTuner")

local minGrip, maxGrip = 0.4, 2
local minPressure, maxPressure = 0.4, 1.6 -- times the stock pressure

local function getRanges(info)
  local ranges = {}
  for axle, name in pairs({front = "Front", rear = "Rear"}) do
    local tires = info[axle]
    if tires then
      ranges["grip" .. name] = {min = minGrip, max = maxGrip, stock = 1}
      local pressure = tires.pressure
      if pressure then
        ranges["pressure" .. name] = {min = pressure * minPressure, max = pressure * maxPressure, stock = pressure}
      end
    end
  end
  return ranges
end

local function getPressure(info, axle)
  return info[axle] and info[axle].pressure
end

-- Other tires can need a very different pressure.
local function onNewInfo(tune, info)
  if getPressure(tune.info, "front") ~= getPressure(info, "front") then tune.settings.pressureFront = nil end
  if getPressure(tune.info, "rear") ~= getPressure(info, "rear") then tune.settings.pressureRear = nil end
end

local M = liveTuner.new({
  infoKey = "tires", getRanges = getRanges, onNewInfo = onNewInfo,
  send = function(settings) simpleTune_bridge.applyTires(settings) end
})

M.dependencies = {"simpleTune_bridge"}

return M
