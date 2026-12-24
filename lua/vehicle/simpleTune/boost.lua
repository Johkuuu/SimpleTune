-- SimpleTune (vehicle side): boost pressure, in PSI.
-- Responsibility: the one place that knows which of the two the engine has. What is done to
-- them is up to turboBoost.lua and superchargerBoost.lua.

local M = {}

local superchargerBoost = require("simpleTune/superchargerBoost")
local turboBoost = require("simpleTune/turboBoost")

local function getData(device, kind)
  local name = (v.data[device.name] or {})[kind]
  return name and v.data[name] or {}
end

-- onModeChange() is called when a drive mode of the car has moved the turbo's boost.
function M.init(device, onModeChange)
  turboBoost.init(device, getData(device, "turbocharger"), onModeChange)
  superchargerBoost.init(device, getData(device, "supercharger"))
end

-- Pressures are in PSI, nil means stock.
function M.apply(turboPSI, superchargerPSI, limitRPM)
  turboBoost.apply(turboPSI, limitRPM)
  superchargerBoost.apply(superchargerPSI, limitRPM)
end

M.onReset = superchargerBoost.onReset
M.getTurboOffset = turboBoost.getOffset

function M.getRanges()
  return {turbo = turboBoost.getRange(), supercharger = superchargerBoost.getRange()}
end

return M
