-- SimpleTune: lists and changes one group of the car's own parts, for example the
-- drivetrain. Each group only undoes its own changes.

local M = {}

local carParts = require("simpleTune/parts/carParts")
local originals = require("simpleTune/parts/originals")
local slotReader = require("simpleTune/parts/slotReader")
local slotGroups = require("simpleTune/parts/slotGroups")
local vehicleConfig = require("simpleTune/vehicleConfig")

local logTag = "simpleTune"

local function readView(groupId, vehicleId)
  local ioCtx, tree = carParts.getIoCtx(vehicleId), vehicleConfig.getPartsTree(vehicleId)
  local slots = slotReader.read(ioCtx, tree, slotGroups.newClassifier(groupId, ioCtx))
  slotReader.sort(slots)
  local entry = vehicleConfig.getEntry(vehicleId)
  local changed = carParts.splitOriginals(vehicleId, entry, tree, groupId) or carParts.findNestedOriginals(entry, slots)
  return {vehicleId = vehicleId, slots = slots, hasChanges = changed ~= nil}
end

-- groupId: see slotGroups.lua
function M.new(groupId)
  local group = {}
  local view -- {vehicleId, slots, hasChanges}, nil if the parts have to be read again

  local function getView()
    local vehicleId = simpleTune_bridge.getState().vehicleId
    if not vehicleId then return {} end
    if not view or view.vehicleId ~= vehicleId then
      local ok, result = pcall(readView, groupId, vehicleId)
      -- The game raises an error once for the parts of a mod that has just been switched off.
      if not ok then ok, result = pcall(readView, groupId, vehicleId) end
      if not ok then log("E", logTag, "Could not read the parts (" .. groupId .. "): " .. tostring(result)) end
      view = ok and result or {vehicleId = vehicleId}
    end
    return view
  end

  -- edit(vehicleId, entry, tree) changes the config. The vehicle is rebuilt in place.
  local function rebuild(name, edit)
    local vehicleId = simpleTune_bridge.getState().vehicleId
    log("I", logTag, name)
    view = nil
    local ok, err = pcall(function()
      local entry, tree = vehicleConfig.getEntry(vehicleId), vehicleConfig.getPartsTree(vehicleId)
      edit(vehicleId, entry, tree)
      vehicleConfig.save(vehicleId, entry, tree)
    end)
    if not ok then log("E", logTag, "Could not change the parts (" .. groupId .. "): " .. tostring(err)) end
  end

  -- Call when the vehicle has (re)spawned, possibly with other parts.
  function group.invalidate() view = nil end

  function group.getSlots() return getView().slots end -- nil if they could not be read
  function group.hasChanges() return getView().hasChanges == true end

  -- fits: list of {slot, option} from getSlots()
  -- changeEntry(entry): optional, for something else in the config that changes with the parts.
  function group.fitAll(name, fits, changeEntry)
    rebuild(name, function(vehicleId, entry, tree)
      for _, fit in ipairs(fits) do carParts.fit(vehicleId, entry, tree, fit.slot.path, fit.option.part) end
      if changeEntry then changeEntry(entry) end
    end)
  end

  function group.fit(slot, option, changeEntry)
    group.fitAll("Fitting: " .. slot.label .. " - " .. option.name, {{slot = slot, option = option}}, changeEntry)
  end

  function group.restoreOriginals()
    local slots = getView().slots
    rebuild("Restoring the original parts (" .. groupId .. ")", function(vehicleId, entry, tree)
      local own, others = carParts.splitOriginals(vehicleId, entry, tree, groupId)
      originals.restoreAll(own, tree)
      originals.restoreAll(carParts.findNestedOriginals(entry, slots), tree)
      entry.originalParts = others
    end)
  end

  return group
end

return M
