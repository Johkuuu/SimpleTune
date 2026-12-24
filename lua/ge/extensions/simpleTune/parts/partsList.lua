-- SimpleTune: fits a whole list of parts into a parts tree at once.

local M = {}

local jbeamIO = require("jbeam/io")
local originals = require("simpleTune/parts/originals")
local slotRules = require("simpleTune/parts/slotRules")
local slotTree = require("simpleTune/parts/slotTree")

-- The slots of a newly fitted part are not in the tree before the game rebuilds the
-- vehicle, so they are added here. The game ignores slots that turn out not to exist.
-- The slots around it may be missing too: they are added without a part, which gives them
-- their default one.
local function addSlot(tree, path)
  local parentPath, name = path:match("^(.*/)([^/]+)/$")
  local parent = parentPath and (slotTree.find(tree, parentPath) or addSlot(tree, parentPath))
  if not parent then return nil end
  local slot = {path = path, children = {}}
  parent.children = parent.children or {}
  parent.children[name] = slot
  return slot
end

local function isRemembered(remembered, path)
  for knownPath in pairs(remembered or {}) do
    if slotTree.isInside(path, knownPath) then return true end
  end
  return false
end

-- parts: slot path -> part name ("" is empty). Changes the tree.
-- The list can come from a stranger's build code. A part that doesn't exist, for example
-- because its mod was removed, or that the slot can't take leaves its slot as it is. Returns
-- the updated originals, see originals.lua, the number of those parts, and the number of
-- parts for slots that this version of the car doesn't have.
function M.fit(ioCtx, tree, remembered, parts)
  local paths, known = tableKeys(parts), jbeamIO.getAvailableParts(ioCtx) or {}
  local canHold = slotRules.new(ioCtx, tree)
  local skipped, unplaced = 0, 0
  table.sort(paths, function(a, b) -- a part comes before its own sub-parts
    if #a ~= #b then return #a < #b end
    return a < b
  end)
  for _, path in ipairs(paths) do
    local slot, partName = slotTree.find(tree, path), parts[path]
    if partName ~= "" and not known[partName] then
      skipped = skipped + 1
    elseif not slot or (slot.chosenPartName or "") ~= partName then
      local isAllowed = canHold(path, partName)
      if isAllowed == false then
        skipped = skipped + 1
      elseif isAllowed and slot then
        remembered = originals.remember(remembered, tree, path)
        slotTree.setPart(ioCtx, slot, partName)
      elseif isAllowed and isRemembered(remembered, path) then
        addSlot(tree, path).chosenPartName = partName
      elseif partName ~= "" then
        unplaced = unplaced + 1
      end
    end
  end
  return remembered, skipped, unplaced
end

return M
