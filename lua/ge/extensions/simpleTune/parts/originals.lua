-- SimpleTune: remembers which parts the car had before SimpleTune changed them.
-- originals: slot path -> copy of the slot. No path is ever inside another one.

local M = {}

local slotTree = require("simpleTune/parts/slotTree")

local function putBack(tree, path, original)
  local slot = slotTree.find(tree, path)
  if not slot then return end -- the player removed it with the game's own menu
  local copy = slotTree.copy(original)
  slot.chosenPartName, slot.children = copy.chosenPartName, copy.children
end

-- Call before the slot at path is changed. Returns the updated originals. Raises an error if the car
-- has no such slot, for example because it was changed with the game's own menu in the meantime.
function M.remember(originals, tree, path)
  local result = shallowcopy(originals or {})
  for knownPath in pairs(result) do
    if slotTree.isInside(path, knownPath) then return result end
  end

  local own = slotTree.find(tree, path)
  if not own then error("the car has no slot " .. tostring(path) .. " any more", 0) end
  local slot = slotTree.copy(own)
  for knownPath, original in pairs(originals or {}) do
    if slotTree.isInside(knownPath, path) then
      putBack(slot, knownPath, original)
      result[knownPath] = nil
    end
  end
  result[path] = slot
  return result
end

function M.restoreAll(originals, tree)
  for path, original in pairs(originals or {}) do putBack(tree, path, original) end
end

return M
