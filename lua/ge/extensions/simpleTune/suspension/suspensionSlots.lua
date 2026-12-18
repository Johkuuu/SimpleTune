-- SimpleTune: recognizes the slots that hold springs, shocks, sway bars and brakes.

local M = {}

-- A slot gets the first category with a matching word.
local categories = {
  {id = "pads", words = {"brakepad"}, order = 6},
  {id = "brakes", words = {"_brake"}, order = 5},
  {id = "abs", words = {"_abs"}, order = 7, isOptional = true},
  {id = "swaybar", words = {"swaybar", "antiroll"}, order = 4, isOptional = true},
  {id = "springs", words = {"coilover", "strut", "spring", "_leaf"}, order = 2},
  {id = "shocks", words = {"shock", "damper"}, order = 3},
  {id = "suspension", words = {"suspension"}, order = 1}
}

-- Slots with such a word only look different, or belong to something else.
local otherWords = {"color", "handbrake", "light", "wiring", "valve", "wheel", "tailgate", "hood", "trunk",
  "canopy", "cabsusp", "brace", "strut_bar", "strutbar", "offest", "offset"}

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
        -- The car falls on its belly without springs, but drives fine without a sway bar.
        local hidden = {[""] = not category.isOptional}
        return {category = category.id, order = category.order, kinds = {[category.id] = true}, hidden = hidden}
      end
    end
  end
end

return M
