-- SimpleTune: recognizes the slots that hold aero parts and things that only add weight.

local M = {}

-- A slot gets the first category with a matching word.
local categories = {
  {id = "wing", words = {"spoiler", "bigwing", "_wing"}, order = 1},
  {id = "splitter", words = {"splitter", "_lip", "airdam", "canard"}, order = 2},
  {id = "underbody", words = {"diffuser", "undertray", "sideskirt"}, order = 3},
  {id = "seats", words = {"seat"}, order = 4},
  {id = "spare", words = {"sparewheel", "sparetire"}, order = 5},
  {id = "cage", words = {"rollcage", "_cage"}, order = 6},
  {id = "cargo", words = {"_load", "roofrack", "roof_accessory", "bullbar"}, order = 7}
}

-- Slots with such a word only look different, or belong to something else. Nobody
-- should drive without a driver's seat either.
local otherWords = {"color", "skin", "light", "lettering", "licenseplate", "cover", "holder", "space", "accessory_",
  "seat_fl", "seats_f", "seatbelt", "belt", "extension", "trailer"}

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
        return {category = category.id, order = category.order, kinds = {[category.id] = true}, hidden = {}}
      end
    end
  end
end

return M
