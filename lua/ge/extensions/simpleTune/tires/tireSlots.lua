-- SimpleTune: recognizes the slots that hold the car's wheels and tires.

local M = {}

local jbeamIO = require("jbeam/io")

local slotWords = {"tire", "wheel"}
-- Slots with such a word that are something else, or tires the car doesn't drive on.
local otherWords = {"spare", "steer", "flywheel", "fifthwheel", "wheeldata", "stack", "load"}

local function containsAny(text, words)
  for _, word in ipairs(words) do
    if text:find(word, 1, true) then return true end
  end
  return false
end

local function hasTire(part)
  for _, row in ipairs(type(part.pressureWheels) == "table" and part.pressureWheels or {}) do
    if type(row) == "table" and tostring(row.hasTire) == "true" then return true end
  end
  return false
end

local function hasTireSlot(part)
  for _, slot in ipairs(part.slots2 or {}) do
    if tostring(slot.name or slot.type):lower():find("tire", 1, true) then return true end
  end
  return false
end

-- Returns a function for slotReader.read.
function M.newClassifier(ioCtx)
  return function(slotName, partNames)
    local name = slotName:lower()
    if not containsAny(name, slotWords) or containsAny(name, otherWords) then return nil end
    -- There are hundreds of wheels to choose from, but the first one already tells what they are.
    for _, partName in ipairs(partNames) do
      local part = jbeamIO.getPart(ioCtx, partName) or {}
      local category = hasTire(part) and "tire" or hasTireSlot(part) and "wheel"
      if category then
        return {
          category = category, order = category == "tire" and 1 or 2, kinds = {[category] = true},
          hidden = {[""] = true}, isAlwaysShown = category == "tire"
        }
      end
    end
  end
end

return M
