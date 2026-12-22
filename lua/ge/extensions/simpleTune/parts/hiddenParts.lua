-- SimpleTune: the car parts that are on no tab, but still decide how a build turns out.
-- A build carries them along, so that it comes out the same on another car of its model.

local M = {}

-- How the game's own cars, and most mods, name the slots that carry the wheels, and the
-- driving aids ("DSE", which brings the ABS).
local carrierNames = {"hub", "subframe", "suspension", "axle", "_dse$"}

local function getName(slot)
  return (slot.path:match("([^/]+)/$") or ""):lower()
end

local function isCarrier(slot)
  local name = getName(slot)
  if name:find("hubcap", 1, true) then return false end
  for _, pattern in ipairs(carrierNames) do
    if name:find(pattern) then return true end
  end
  return false
end

-- Also the slot of an electric car's front motor, and the car's own engine under a swapped
-- one. That one still matters: the gearbox slots belong to it, and an engine without an
-- exhaust breathes through the car's.
local function isEngine(slot, model)
  return getName(slot):find("_engine$") ~= nil or simpleTune_catalog.findEngine(model, slot.chosenPartName) ~= nil
end

-- parts: slot path -> part name, what the build has already. Returns the others in the
-- same format, or nil if there are none.
function M.find(model, tree, parts)
  local result = {}

  -- Some slots decide which slots come after them: a wheel hub with five bolts brings other
  -- wheels than one with four. So the carriers are added, everything inside the engine, and
  -- what sits between two parts of the build. Other slots, like the body or the frame, stay
  -- as they are: they would turn the car into another one.
  -- Returns true if the slot or one inside it belongs to the build.
  local function visit(slot, isBelowPart, isInEngine)
    local isPart, holdsPart = parts[slot.path] ~= nil, false
    isInEngine = isInEngine or isEngine(slot, model)
    for _, child in pairs(slot.children or {}) do
      if child.path and visit(child, isBelowPart or isPart, isInEngine) then holdsPart = true end
    end
    if isPart then return true end
    if isInEngine or isCarrier(slot) or isBelowPart and holdsPart then result[slot.path] = slot.chosenPartName or "" end
    return holdsPart
  end

  visit(tree, false, false)
  return next(result) and result or nil
end

return M
