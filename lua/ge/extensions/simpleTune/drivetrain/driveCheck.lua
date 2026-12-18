-- SimpleTune: tells whether a drivetrain part gets drive from the engine.
-- Responsibility: compare what a part connects to with the devices the car really
-- has (see driveDevices.lua on the vehicle side). No part is changed here.
--
-- Example: a front differential takes its drive from the second output of the
-- transfer case. A rear-wheel-drive transfer case has no second output, so no
-- front differential can do anything behind it.

local M = {}

local jbeamIO = require("jbeam/io")

local maxDepth = 6 -- sub-parts of sub-parts, far more than any car has

-- Only these follow another part. A gearbox or motor is never hidden.
local followers = {differential = true, finalDrive = true, transferCase = true}

-- A part's own drivetrain rows: {type, name, input name, input number, ...}.
local function addRows(part, rows)
  for _, row in ipairs(type(part.powertrain) == "table" and part.powertrain or {}) do
    if type(row) == "table" and row[1] ~= "type" and type(row[2]) == "string" and type(row[3]) == "string" then
      table.insert(rows, row)
    end
  end
end

-- The rows of a part and of the sub-parts it brings along, for example a
-- differential with its driveshaft.
local function collectRows(ioCtx, partName, rows, depth)
  local part = partName ~= "" and jbeamIO.getPart(ioCtx, partName)
  if not part or depth > maxDepth then return rows end
  addRows(part, rows)
  for _, slotDef in ipairs(type(part.slots2) == "table" and part.slots2 or {}) do
    if type(slotDef) == "table" and type(slotDef.default) == "string" then
      collectRows(ioCtx, slotDef.default, rows, depth + 1)
    end
  end
  return rows
end

local function hasPort(device, number)
  for _, port in ipairs(device.ports or {}) do
    if port == number then return true end
  end
  return false
end

-- Would this part get drive if it were fitted now? Nil if it has no devices of its
-- own, so nothing can be said.
function M.wouldBeDriven(ioCtx, devices, partName)
  local rows = collectRows(ioCtx, partName, {}, 0)
  local own, hasInput = {}, false
  for _, row in ipairs(rows) do own[row[2]] = true end
  for _, row in ipairs(rows) do
    if not own[row[3]] then
      hasInput = true
      local source = devices[row[3]]
      if not (source and source.driven and hasPort(source, tonumber(row[4]) or 1)) then return false end
    end
  end
  return hasInput or nil
end

-- Is the fitted part getting drive? Nil if the slot is empty or has no devices.
function M.isChosenDriven(ioCtx, devices, slot)
  local part = slot.chosen ~= "" and jbeamIO.getPart(ioCtx, slot.chosen)
  if not part then return nil end
  local rows = {}
  addRows(part, rows)
  if #rows == 0 then return nil end
  for _, row in ipairs(rows) do
    if devices[row[2]] and devices[row[2]].driven then return true end
  end
  return false
end

-- False if nothing that fits this slot could get drive right now. Unknown counts
-- as true, so a slot is only hidden when that is certain.
function M.hasDrive(ioCtx, devices, slot)
  if not followers[slot.category] then return true end
  if M.isChosenDriven(ioCtx, devices, slot) then return true end
  local hasOption = false
  for _, option in ipairs(slot.options) do
    if option.part ~= "" then
      hasOption = true
      if M.wouldBeDriven(ioCtx, devices, option.part) ~= false then return true end
    end
  end
  return not hasOption
end

return M
