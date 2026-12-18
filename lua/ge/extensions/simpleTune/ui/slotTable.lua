-- SimpleTune: table with one dropdown per part slot.

local M = {}

local im = ui_imgui
local widgets = require("simpleTune/ui/widgets")

-- The table does not scroll by itself: the page it is on scrolls as a whole.
local tableFlags = im.TableFlags_RowBg

-- Returns the picked option, if any.
local function drawSlot(slot, info)
  im.TableNextColumn()
  im.AlignTextToFramePadding()
  im.TextUnformatted(slot.label)
  widgets.info(info, slot.label)
  im.TableNextColumn()
  return widgets.dropdown((slot.source or "") .. slot.path, slot.options, slot.chosenName, function(option)
    return option.part == slot.chosen
  end)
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
