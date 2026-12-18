-- SimpleTune: turns a parts tree into the short list of slots shown to the player.
-- Which slots are listed is up to a classifier, see engineSlots.lua and slotGroups.lua.

local M = {}

local jbeamIO = require("jbeam/io")
local names = require("simpleTune/names")

local slotNamePrefix = "ui.vehicleconfig.slot.description."

local function getSlotLabel(slotInfo, slotName)
  local description = slotInfo.description
  if type(description) == "string" and description ~= "" then
    return core_locales.translateWithPrefixFallback(description, slotNamePrefix)
  end
  return names.translate(description) or slotName
end

local function getOptions(slot, slotInfo, partInfo, hidden)
  local options = {}
  -- A slot that was just restored has no options until the car is rebuilt.
  for _, partName in ipairs(slot.suitablePartNames or {}) do
    local info = partInfo[partName]
    if info and (not (info.isAuxiliary or hidden[partName]) or partName == slot.chosenPartName) then
      local name = names.translate(info.description)
      table.insert(options, {part = partName, name = name and name ~= "" and name or partName})
    end
  end
  table.sort(options, function(a, b)
    if a.name ~= b.name then return a.name < b.name end
    return a.part < b.part
  end)
  -- "coreSlot" marks parts a vehicle can't do without. Some files write it as text.
  local isOptional = not slotInfo.coreSlot or slotInfo.coreSlot == "false"
  if (slot.chosenPartName or "") == "" or isOptional and not hidden[""] then
    table.insert(options, 1, {part = "", name = "None"})
  end
  return options
end

local function getChosenName(options, partName)
  for _, option in ipairs(options) do
    if option.part == partName then return option.name end
  end
  return partName == "" and "None" or partName
end

-- classify(slotName, partNames) returns nil for slots that are not wanted, otherwise
-- {category, order, kinds, hidden, isAlwaysShown}. The last two are optional:
-- hidden is part name -> true, isAlwaysShown lists the slot even with a single part.
-- Returns a list of {path, label, category, order, kinds, chosen, chosenName, options}.
function M.read(ioCtx, tree, classify)
  local partInfo = jbeamIO.getAvailableParts(ioCtx)
  local result = {}

  local function addSlot(slotName, slot, slotInfo)
    local class = classify(slotName, slot.suitablePartNames or {})
    if not class then return end
    local options = getOptions(slot, slotInfo, partInfo, class.hidden or {})
    if #options < (class.isAlwaysShown and 1 or 2) then return end -- nothing to choose
    local chosen = slot.chosenPartName or ""
    table.insert(result, {
      path = slot.path, label = getSlotLabel(slotInfo, slotName), order = class.order,
      category = class.category, kinds = class.kinds, options = options,
      chosen = chosen, chosenName = getChosenName(options, chosen)
    })
  end

  local function visit(parent)
    local parentInfo = partInfo[parent.chosenPartName]
    local slotInfos = parentInfo and parentInfo.slotInfoUi or {}
    for slotName, slot in pairs(parent.children or {}) do
      addSlot(slotName, slot, slotInfos[slotName] or {})
      visit(slot)
    end
  end

  visit(tree)
  return result
end

function M.sort(slots)
  table.sort(slots, function(a, b)
    if a.order ~= b.order then return a.order < b.order end
    if a.label ~= b.label then return a.label < b.label end
    return a.path < b.path
  end)
end

return M
