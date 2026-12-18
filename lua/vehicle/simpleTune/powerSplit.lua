-- SimpleTune (vehicle side): power split between the front and rear wheels.
-- Responsibility: adjust the center differential, if the vehicle has one.

local M = {}

local driveline = require("simpleTune/driveline")

local largeSections = {nodes = true, beams = true, triangles = true, flexbodies = true, props = true} -- not worth searching

local differential
local isRearFirst -- the differential's first output leads to the rear wheels
local stockRear   -- share of the power that goes to the rear, 0 to 1

-- A lock that can't be opened always shares the power evenly.
local function isAdjustable(device)
  for _, mode in ipairs(device.availableModes) do
    if mode ~= "locked" and mode ~= "dually" then return true end
  end
  return false
end

-- Some cars steer their center differential with a computer that sets the split
-- many times per second. It would overwrite the setting, so those have no slider.
local function isComputerControlled(name)
  local function mentions(data, depth)
    if data.differentialName == name then return true end
    if depth == 0 then return false end
    for _, value in pairs(data) do
      if type(value) == "table" and mentions(value, depth - 1) then return true end
    end
    return false
  end
  for key, section in pairs(v.data) do
    if type(section) == "table" and not largeSections[key] and mentions(section, 2) then return true end
  end
  return false
end

function M.init()
  differential, stockRear = nil, nil
  local device, rearFirst = driveline.findCenterDifferential()
  if not device or not isAdjustable(device) or isComputerControlled(device.name) then return end
  differential, isRearFirst = device, rearFirst
  stockRear = rearFirst and device.diffTorqueSplitA or device.diffTorqueSplitB
end

-- Nil if the split can't be changed.
function M.getStock()
  return stockRear
end

function M.apply(rearShare)
  if not differential then return end
  local rear = rearShare or stockRear
  local first = isRearFirst and rear or 1 - rear
  differential.diffTorqueSplitA, differential.diffTorqueSplitB = first, 1 - first
end

return M
