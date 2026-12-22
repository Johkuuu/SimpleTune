-- SimpleTune: fits a whole list of parts into a parts tree at once.

local M = {}

local jbeamIO = require("jbeam/io")
local originals = require("simpleTune/parts/originals")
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
-- A part that doesn't exist, for example because its mod was removed, leaves its slot as
-- it is. Returns the updated originals, see originals.lua, the number of those parts, and
-- the number of parts for slots that this version of the car doesn't have.
function M.fit(ioCtx, tree, remembered, parts)
  local paths, known = tableKeys(parts), jbeamIO.getAvailableParts(ioCtx) or {}
  local skipped, unplaced = 0, 0
  table.sort(paths, function(a, b) -- a part comes before its own sub-parts
    if #a ~= #b then return #a < #b end
    return a < b
  end)
  for _, path in ipairs(paths) do
    local slot = slotTree.find(tree, path)
    if parts[path] ~= "" and not known[parts[path]] then
      skipped = skipped + 1
    elseif slot and (slot.chosenPartName or "") ~= parts[path] then
      remembered = originals.remember(remembered, tree, path)
      slotTree.setPart(ioCtx, slot, parts[path])
    elseif not slot and isRemembered(remembered, path) then
      slot = addSlot(tree, path)
      if slot then slot.chosenPartName = parts[path] end
    elseif not slot and parts[path] ~= "" then
      unplaced = unplaced + 1
    end
  end
  return remembered, skipped, unplaced
end

return M
