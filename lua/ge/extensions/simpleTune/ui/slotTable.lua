-- SimpleTune: table with one dropdown per part slot.

local M = {}

local im = ui_imgui
local widgets = require("simpleTune/ui/widgets")

-- The table does not scroll by itself: the page it is on scrolls as a whole.
local tableFlags = im.TableFlags_RowBg

-- slot -> {id, isCurrent}, made once per slot list instead of every frame
local slotHelpers = setmetatable({}, {__mode = "k"})

local function getHelpers(slot)
  local helpers = slotHelpers[slot]
  if not helpers then
    helpers = {
      id = (slot.source or "") .. slot.path,
      isCurrent = function(option) return option.part == slot.chosen end
    }
    slotHelpers[slot] = helpers
  end
  return helpers
end

-- Returns the picked option, if any.
local function drawSlot(slot, info)
  im.TableNextColumn()
  im.AlignTextToFramePadding()
  im.TextUnformatted(slot.label)
  widgets.info(info, slot.label)
  im.TableNextColumn()
  local helpers = getHelpers(slot)
  return widgets.dropdown(helpers.id, slot.options, slot.chosenName, helpers.isCurrent)
end

-- getInfo(slot) returns what the slot's info icon shows, see partInfo.lua. Returns the slot and the option the player
-- picked, or nil.
function M.draw(id, slots, getInfo)
  if not im.BeginTable(id, 2, tableFlags) then return nil end
  im.TableSetupColumn("Slot", im.TableColumnFlags_WidthStretch, 1)
  im.TableSetupColumn("Part", im.TableColumnFlags_WidthStretch, 2)
  local pickedSlot, pickedOption
  for _, slot in ipairs(slots) do
    local option = drawSlot(slot, getInfo(slot))
    if option and option.part ~= slot.chosen then pickedSlot, pickedOption = slot, option end
  end
  im.EndTable()
  return pickedSlot, pickedOption
end

return M
