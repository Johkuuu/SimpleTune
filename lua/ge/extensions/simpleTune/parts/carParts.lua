-- SimpleTune: changes the car's own parts and remembers the original ones.
-- All tabs with parts share this, but each one only undoes its own changes.

local M = {}

local originals = require("simpleTune/parts/originals")
local slotGroups = require("simpleTune/parts/slotGroups")
local slotTree = require("simpleTune/parts/slotTree")

function M.getIoCtx(vehicleId)
  return core_vehicle_manager.getVehicleData(vehicleId).ioCtx
end

-- Changes a config entry and a parts tree that the caller still has to save.
function M.fit(vehicleId, entry, tree, path, partName)
  entry.originalParts = originals.remember(entry.originalParts, tree, path)
  slotTree.setPart(M.getIoCtx(vehicleId), slotTree.find(tree, path), partName)
end

-- Splits the remembered parts into those of one group (see slotGroups.lua) and all
-- others. Either one is nil if there is nothing to undo.
function M.splitOriginals(vehicleId, entry, tree, groupId)
  local findGroup = slotGroups.newFinder(M.getIoCtx(vehicleId))
  local own, others
  for path, original in pairs(entry.originalParts or {}) do
    local slot = slotTree.find(tree, path)
    local slotGroup = slot and findGroup(path:match("([^/]+)/$") or "", slot.suitablePartNames or {}) or slotGroups.engine
    if slotGroup == groupId then
      own = own or {}
      own[path] = original
    else
      others = others or {}
      others[path] = original
    end
  end
  return own, others
end

-- A group's parts can sit inside a slot that another tab changed first, for example
-- tires under a changed suspension. Their originals are part of that slot's copy, so
-- they are found by comparing with it. slots: the group's slots from slotReader.lua.
-- Returns slot path -> original slot, or nil if nothing differs.
function M.findNestedOriginals(entry, slots)
  local nested
  for _, slot in ipairs(slots or {}) do
    for path, original in pairs(entry.originalParts or {}) do
      local before = path ~= slot.path and slotTree.isInside(slot.path, path) and slotTree.find(original, slot.path)
      if before and (before.chosenPartName or "") ~= (slot.chosen or "") then
        nested = nested or {}
        nested[slot.path] = before
      end
    end
  end
  return nested
end

return M
