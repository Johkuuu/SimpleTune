-- SimpleTune: the car parts that are on no tab, but still decide how a build turns out.
-- A build carries them along, so that it comes out the same on another car of its model.

local M = {}

local carParts = require("simpleTune/parts/carParts")
local engineSlots = require("simpleTune/parts/engineSlots")
local slotReader = require("simpleTune/parts/slotReader")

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

-- How the game's own cars, and most mods, name the slots that carry the wheels, the driving
-- aids ("DSE", which brings the ABS) and the engine or the front motor of an electric car.
local carrierNames = {"hub", "subframe", "suspension", "axle", "_dse$", "_engine$"}

local function isCarrier(slot)
  local name = (slot.path:match("([^/]+)/$") or ""):lower()
  if name:find("hubcap", 1, true) then return false end
  for _, pattern in ipairs(carrierNames) do
    if name:find(pattern) then return true end
  end
  return false
end

-- Some slots decide which slots come after them: a wheel hub with five bolts brings other
-- wheels than one with four. So the carriers are added, and what sits between two parts of
-- the build. Other slots, like the body or the frame, stay as they are: they would turn the
-- car into another one.
-- Returns true if the slot or one inside it belongs to the build.
local function addCarriers(result, slot, parts, isBelowPart)
  local isPart, holdsPart = parts[slot.path] ~= nil, false
  for _, child in pairs(slot.children or {}) do
    if child.path and addCarriers(result, child, parts, isBelowPart or isPart) then holdsPart = true end
  end
  if isPart then return true end
  if isCarrier(slot) or isBelowPart and holdsPart then result[slot.path] = slot.chosenPartName or "" end
  return holdsPart
end

-- parts: slot path -> part name, what the build has already. Returns the others in the
-- same format, or nil if there are none.
function M.find(vehicleId, model, tree, parts, isSwapped)
  local result = {}
  if isSwapped then addOwnEngine(result, vehicleId, model, tree) end
  addCarriers(result, tree, tableMerge(shallowcopy(result), parts), false)
  for path in pairs(parts) do result[path] = nil end
  return next(result) and result or nil
end

return M
