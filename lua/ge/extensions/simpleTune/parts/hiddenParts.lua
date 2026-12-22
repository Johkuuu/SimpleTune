-- SimpleTune: the car parts that are on no tab, but still decide how a build turns out.
-- A build carries them along, so that it comes out the same on another car of its model.

local M = {}

local carParts = require("simpleTune/parts/carParts")
local engineSlots = require("simpleTune/parts/engineSlots")
local slotReader = require("simpleTune/parts/slotReader")
local slotTree = require("simpleTune/parts/slotTree")

-- The car's own engine and its parts stay in the car under a swapped engine: the gearbox
-- slots belong to it, and an engine without an exhaust breathes through the car's.
local function addOwnEngine(result, vehicleId, model, tree)
  local function visit(slot)
    if simpleTune_catalog.findEngine(model, slot.chosenPartName) then result[slot.path] = slot.chosenPartName end
    for _, child in pairs(slot.children or {}) do visit(child) end
  end
  visit(tree)
  local ioCtx = carParts.getIoCtx(vehicleId)
  local classify = engineSlots.newClassifier(ioCtx, function() return true end)
  for _, slot in ipairs(slotReader.read(ioCtx, tree, classify)) do result[slot.path] = slot.chosen end
end

-- The words the game's own cars, and most mods, use for the slots that carry the wheels.
local carrierNames = {"hub", "subframe", "suspension", "axle"}

local function isCarrier(slot)
  local name = slot.path:match("([^/]+)/$") or ""
  for _, word in ipairs(carrierNames) do
    if name:lower():find(word, 1, true) then return true end
  end
  return false
end

local function findNext(slot, path)
  for _, child in pairs(slot.children or {}) do
    if child.path and slotTree.isInside(path, child.path) then return child end
  end
end

-- Some slots decide which slots come after them: a wheel hub with five bolts brings other
-- wheels than one with four. They matter if they sit between two of the build's slots, or
-- carry the wheels. Others above the build's parts stay as they are: a body or a frame would
-- turn the car into another one.
local function addBetween(result, tree, parts)
  for path in pairs(parts) do
    local slot, isBelowPart = tree, false
    while slot and slot.path ~= path do
      if parts[slot.path] then
        isBelowPart = true
      elseif (isBelowPart or isCarrier(slot)) and #(slot.suitablePartNames or {}) > 1 then
        result[slot.path] = slot.chosenPartName or ""
      end
      slot = findNext(slot, path)
    end
  end
end

-- parts: slot path -> part name, what the build has already. Returns the others in the
-- same format, or nil if there are none.
function M.find(vehicleId, model, tree, parts, isSwapped)
  local result = {}
  if isSwapped then addOwnEngine(result, vehicleId, model, tree) end
  addBetween(result, tree, tableMerge(shallowcopy(result), parts))
  for path in pairs(parts) do result[path] = nil end
  return next(result) and result or nil
end

return M
