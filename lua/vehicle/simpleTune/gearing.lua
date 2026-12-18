-- SimpleTune (vehicle side): overall gearing.
-- Responsibility: make all gears longer or shorter by the same amount. That has the
-- same effect as another final drive, and works with every type of gearbox.

local M = {}

local driveline = require("simpleTune/driveline")

-- Ratios a gearbox currently uses. It only reads its gear table again on a shift.
local currentFields = {"gearRatio", "desiredGearRatio", "gearRatio1", "gearRatio2"}
local limitFields = {"minGearRatio", "maxGearRatio"}

local gearbox
local stock   -- {limits = {field = ratio}, gears = {gear = ratio}}
local applied -- factor the ratios are multiplied by right now

function M.init()
  applied = 1
  local device = driveline.getGearbox()
  if not device then return end
  stock = {limits = {}, gears = shallowcopy(device.gearRatios or {})}
  for _, field in ipairs(limitFields) do stock.limits[field] = device[field] end
  gearbox = device
end

local function scaleGears(ratios, factor)
  for gear, ratio in pairs(ratios or {}) do
    if ratio ~= 0 then ratios[gear] = stock.gears[gear] * factor end -- 0 is neutral or a broken gear
  end
end

-- gearing: 1 is stock, 1.2 is 20% more speed at the same revs.
function M.apply(gearing)
  local factor = 1 / (gearing or 1)
  if not gearbox or factor == applied then return end

  scaleGears(gearbox.gearRatios, factor)
  scaleGears(gearbox.initialGearRatios, factor) -- manual gearboxes go back to these on a reset
  for field, ratio in pairs(stock.limits) do gearbox[field] = ratio * factor end
  for _, field in ipairs(currentFields) do
    if gearbox[field] then gearbox[field] = gearbox[field] * factor / applied end
  end
  applied = factor
  powertrain.calculateTreeInertia()
end

return M
