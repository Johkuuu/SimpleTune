-- SimpleTune: fits a whole list of parts into a parts tree at once.

local M = {}

local originals = require("simpleTune/parts/originals")
local slotTree = require("simpleTune/parts/slotTree")

-- The slots of a newly fitted part are not in the tree before the game rebuilds the
-- vehicle, so they are added here. The game ignores slots that turn out not to exist.
local function addSlot(tree, path)
  local parentPath, name = path:match("^(.*/)([^/]+)/$")
  local parent = parentPath and slotTree.find(tree, parentPath)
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
-- Returns the updated originals, see originals.lua.
function M.fit(ioCtx, tree, remembered, parts)
  local paths = tableKeys(parts)
  table.sort(paths, function(a, b) -- a part comes before its own sub-parts
    if #a ~= #b then return #a < #b end
    return a < b
  end)
  for _, path in ipairs(paths) do
    local slot = slotTree.find(tree, path)
    if slot and (slot.chosenPartName or "") ~= parts[path] then
      remembered = originals.remember(remembered, tree, path)
      slotTree.setPart(ioCtx, slot, parts[path])
    elseif not slot and isRemembered(remembered, path) then
      slot = addSlot(tree, path)
      if slot then slot.chosenPartName = parts[path] end
    end
  end
  return remembered
end

return M
