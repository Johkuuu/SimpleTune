-- SimpleTune: helpers for the game's parts tree.
-- A slot in the tree is {path, chosenPartName, children = {slot name -> slot}}.
-- An empty slot has "" as its part. A missing slot gets its default part.

local M = {}

local jbeamIO = require("jbeam/io")

function M.isInside(path, parentPath)
  return path:sub(1, #parentPath) == parentPath
end

-- Returns nil if the tree has no slot with that path.
function M.find(slot, path)
  if slot.path == path then return slot end
  for _, child in pairs(slot.children or {}) do
    if child.path and M.isInside(path, child.path) then return M.find(child, path) end
  end
end

-- Returns the slot that holds the given part, nil if there is none.
function M.findPart(slot, partName)
  if slot.chosenPartName == partName then return slot end
  for _, child in pairs(slot.children or {}) do
    local found = M.findPart(child, partName)
    if found then return found end
  end
end

-- Copies only what is needed to fit the same parts again.
function M.copy(slot)
  local result = {path = slot.path, chosenPartName = slot.chosenPartName}
  if slot.children then
    result.children = {}
    for name, child in pairs(slot.children) do result.children[name] = M.copy(child) end
  end
  return result
end

-- Removes sub-parts that came with the current part, so that a new part brings its
-- own. Sub-parts picked by the player stay.
local function dropDefaultChildren(ioCtx, slot)
  if not slot.children then return end
  local part = jbeamIO.getPart(ioCtx, slot.chosenPartName) or {}
  for _, slotDef in ipairs(part.slots2 or {}) do
    local name = slotDef.name or slotDef.type
    local child = slot.children[name]
    if child then
      dropDefaultChildren(ioCtx, child)
      local isDefault = (child.chosenPartName or "") == (slotDef.default or "")
      if isDefault and tableIsEmpty(child.children or {}) then slot.children[name] = nil end
    end
  end
end

-- ioCtx is the game's handle for the vehicle's part files.
function M.setPart(ioCtx, slot, partName)
  dropDefaultChildren(ioCtx, slot)
  slot.chosenPartName = partName
end

return M
