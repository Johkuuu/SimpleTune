-- SimpleTune: recognizes the slots that hold the steering rack, steering box and
-- power steering.

local M = {}

-- A slot gets the first category with a matching word.
local categories = {
  {id = "power", words = {"power_steering", "powersteering"}, order = 3, isOptional = true},
  {id = "box", words = {"steeringbox"}, order = 2},
  {id = "steering", words = {"steering"}, order = 1}
}

-- Slots with such a word only look different, or belong to something else.
local otherWords = {"column", "wheel", "cover", "color", "traffic", "lettering", "damper"}

local function containsAny(text, words)
  for _, word in ipairs(words) do
    if text:find(word, 1, true) then return true end
  end
  return false
end

-- Returns a function for slotReader.read.
function M.newClassifier()
  return function(slotName)
    local name = slotName:lower()
    if containsAny(name, otherWords) then return nil end
    for _, category in ipairs(categories) do
      if containsAny(name, category.words) then
        -- A car can't be steered without a rack, but it can without the power assistance.
        local hidden = {[""] = not category.isOptional}
        return {category = category.id, order = category.order, kinds = {[category.id] = true}, hidden = hidden}
      end
    end
  end
end

return M
