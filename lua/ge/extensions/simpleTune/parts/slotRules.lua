-- SimpleTune: tells whether a part may go into a slot, for a list of parts that comes from
-- outside: a saved build or a build code. The game doesn't refuse an empty slot the car can't
-- do without, and swaps a part of the wrong kind for the default one without telling.

local M = {}

local jbeamIO = require("jbeam/io")
local slotSystem = require("jbeam/slotSystem")
local slotTree = require("simpleTune/parts/slotTree")

local maxLevels = 50 -- the game goes no deeper either, and can't read a tree of 100 levels back

-- ioCtx is the game's handle for the vehicle's part files, tree the car's parts tree, which
-- may change between two calls. Returns canHold(path, partName): true, false if the slot can't
-- take the part, nil if the car has no such slot.
function M.new(ioCtx, tree)
  local parts = {} -- part name -> the part, false if there is none; reading one takes a while

  local function getPart(partName)
    if parts[partName] == nil then
      local ok, part = pcall(jbeamIO.getPart, ioCtx, partName)
      parts[partName] = ok and part or false
    end
    return parts[partName]
  end

  -- The slot as the part it belongs to describes it. A slot that is not in the tree yet comes
  -- with a part that has just been fitted, or with that part's default ones.
  local function findSlotDef(path)
    local parentPath, name = path:match("^(.*/)([^/]+)/$")
    if not parentPath then return nil end
    local parent = slotTree.find(tree, parentPath)
    local partName = parent and parent.chosenPartName
    if not partName then
      local parentDef = findSlotDef(parentPath)
      partName = parentDef and parentDef.default
    end
    local part = type(partName) == "string" and partName ~= "" and getPart(partName)
    for _, slotDef in ipairs(part and (part.slots2 or part.slots) or {}) do
      if (slotDef.name or slotDef.type) == name then return slotDef end
    end
  end

  return function(path, partName)
    local _, levels = path:gsub("/", "")
    local slotDef = levels <= maxLevels and findSlotDef(path)
    if not slotDef then return nil end
    -- "coreSlot" marks what a vehicle can't do without. Some files write it as text.
    if partName == "" then return not slotDef.coreSlot or slotDef.coreSlot == "false" end
    local part = getPart(partName)
    return part ~= false and (slotSystem.partFitsSlot(part, slotDef)) == true
  end
end

return M
