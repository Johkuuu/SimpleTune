-- SimpleTune: changes the car's own parts and remembers the original ones.
-- All tabs with parts share this, but each one only undoes its own changes.

local M = {}

local jbeamIO = require("jbeam/io")
local originals = require("simpleTune/parts/originals")
local slotGroups = require("simpleTune/parts/slotGroups")
local slotTree = require("simpleTune/parts/slotTree")

local logTag = "simpleTune"
local messageTime = 8 -- seconds

local loadedDirectories = {} -- directory -> true, since this Lua session started

-- When the game's Lua is reloaded (Ctrl+L), the game forgets the part files of the cars
-- that already exist. Some of its functions read them again by themselves, but
-- jbeamIO.getPart raises an error instead, so they are read here once.
local function ensureLoaded(ioCtx)
  for _, directory in ipairs(ioCtx.preloadedDirs) do
    if not loadedDirectories[directory] then
      jbeamIO.startLoading(ioCtx.preloadedDirs)
      for _, loaded in ipairs(ioCtx.preloadedDirs) do loadedDirectories[loaded] = true end
      return
    end
  end
end

-- The game's handle for the car's part files, ready for use with jbeam/io.
function M.getIoCtx(vehicleId)
  local ioCtx = core_vehicle_manager.getVehicleData(vehicleId).ioCtx
  if type(ioCtx) == "table" and type(ioCtx.preloadedDirs) == "table" then ensureLoaded(ioCtx) end
  return ioCtx
end

-- For a change that failed: without a word it would look as if the click had been missed.
-- what: the action for the log, for example "fit the part".
function M.reportFailure(what, err)
  log("E", logTag, string.format("Could not %s: %s", what, tostring(err)))
  ui_message("SimpleTune: the parts could not be changed. See the console for details.", messageTime, "simpleTuneParts", "warning")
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
