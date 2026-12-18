-- SimpleTune: finds out which types of tires (sport, race, drift, ...) fit a car.

local M = {}

local jbeamIO = require("jbeam/io")

-- A tire gets the first type with a matching word, so the special ones come first.
local rules = {
  {id = "drift", words = {"drift"}},
  {id = "drag", words = {"drag"}},
  {id = "rally", words = {"rally"}},
  {id = "offroad", words = {"terrain", "offroad", "off-road", "crawler", "mud", "desert", "sand"}},
  {id = "race", words = {"race", "slick"}},
  {id = "sport", words = {"sport", "radial t/a"}},
  {id = "standard", words = {"standard", "bias ply", "heavy duty", "whitewall", "vintage"}}
}

-- Shown in this order.
local types = {
  {id = "standard", label = "Standard", hint = "Everyday tires with modest grip."},
  {id = "sport", label = "Sport", hint = "Good grip on the road, also in the wet."},
  {id = "race", label = "Race", hint = "The most grip on asphalt, but poor on dirt."},
  {id = "drift", label = "Drift", hint = "Made for controlled slides."},
  {id = "drag", label = "Drag", hint = "Huge grip when launching in a straight line."},
  {id = "rally", label = "Rally", hint = "For gravel and mixed roads."},
  {id = "offroad", label = "Off-road", hint = "For mud, sand and rocks. Less grip on asphalt."}
}

-- Names can be text or nested translation entries. Their keys are in English.
local function flatten(name)
  if type(name) ~= "table" then return tostring(name or "") end
  local words = {}
  for _, value in pairs(name) do table.insert(words, flatten(value)) end
  return table.concat(words, " ")
end

local function findType(text)
  for _, rule in ipairs(rules) do
    for _, word in ipairs(rule.words) do
      if text:find(word, 1, true) then return rule.id end
    end
  end
end

local function describe(ioCtx, partName)
  local part = jbeamIO.getPart(ioCtx, partName) or {}
  local tire = {type = findType((partName .. " " .. flatten(part.information and part.information.name)):lower())}
  for _, row in ipairs(type(part.pressureWheels) == "table" and part.pressureWheels or {}) do
    if type(row) == "table" then
      tire.radius = tonumber(row.radius) or tire.radius
      tire.width = tonumber(row.tireWidth) or tire.width
    end
  end
  return tire
end

local function getSizeDifference(a, b)
  return math.abs((a.radius or 0) - (b.radius or 0)) + math.abs((a.width or 0) - (b.width or 0))
end

-- The tire of each type that is closest in size to the fitted one: type id -> option.
local function findBestOptions(ioCtx, slot)
  local fitted = describe(ioCtx, slot.chosen)
  local best, differences = {}, {}
  for _, option in ipairs(slot.options) do
    local tire = describe(ioCtx, option.part)
    local difference = option.part == slot.chosen and -1 or getSizeDifference(tire, fitted)
    if tire.type and difference < (differences[tire.type] or math.huge) then
      best[tire.type], differences[tire.type] = option, difference
    end
  end
  return best
end

-- slots: from slotReader. Returns a list of {id, label, hint, fits, missing}.
--   fits     list of {slot, option}, one per axle
--   missing  list of the slots that have no tire of this type
function M.read(ioCtx, slots)
  local tireSlots, bestOptions = {}, {}
  for _, slot in ipairs(slots) do
    if slot.category == "tire" then
      table.insert(tireSlots, slot)
      table.insert(bestOptions, findBestOptions(ioCtx, slot))
    end
  end

  local result = {}
  for _, tireType in ipairs(types) do
    local fits, missing = {}, {}
    for i, slot in ipairs(tireSlots) do
      local option = bestOptions[i][tireType.id]
      if option then table.insert(fits, {slot = slot, option = option}) else table.insert(missing, slot) end
    end
    if #fits > 0 then
      table.insert(result, {id = tireType.id, label = tireType.label, hint = tireType.hint, fits = fits, missing = missing})
    end
  end
  return result
end

return M
