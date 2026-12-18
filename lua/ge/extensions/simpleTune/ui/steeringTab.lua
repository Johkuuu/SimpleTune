-- SimpleTune: Steering tab. The car's own wheel alignment settings within the game's
-- limits, and one dropdown per steering part.

local M = {}

local im = ui_imgui
local alignment = require("simpleTune/steering/alignment")
local slotTable = require("simpleTune/ui/slotTable")
local infoTexts = require("simpleTune/ui/infoTexts")
local partInfo = require("simpleTune/ui/partInfo").steering
local widgets = require("simpleTune/ui/widgets")

M.id = "steering"
M.title = "Steering"
M.group = "handling" -- the menu category, see tabGroups.lua
M.order = 29

local texts, common = infoTexts.steering, infoTexts.common

local labelWidth = 190 -- room for the longest label and its info icon next to a slider
local narrowestSlider = 90
local displays = {} -- unit -> number format
local rowStart = im.ImVec2(1, 0) -- reused, so that nothing is created per frame

local function getDisplay(unit)
  if not displays[unit] then
    displays[unit] = unit == "%" and "%+.0f %%" or "%.3f " .. unit:gsub("%%", "%%%%")
  end
  return displays[unit]
end

local function drawSlider(setting, width)
  local steering = simpleTune_steering
  local shown = alignment.toShown(setting, steering.getValue(setting))
  im.SetNextItemWidth(width)
  local value = widgets.slider(setting.label .. "##" .. setting.name, shown, setting.minShown, setting.maxShown,
    getDisplay(setting.unit), texts[setting.kind] or texts.other)
  if not value then return end
  if setting.unit == "%" then value = math.floor(value + 0.5) end
  steering.setValue(setting, alignment.fromShown(setting, value))
end

-- Front settings go on the left and rear ones on the right, the same kind side by side.
local function drawRows(settings, secondColumn, width)
  local leftKind -- the kind on the left of the current row, while its right side is free
  for _, setting in ipairs(settings) do
    if setting.axle == "rear" then
      if leftKind ~= setting.kind then
        rowStart.y = im.GetFrameHeight()
        im.Dummy(rowStart) -- nothing on the left
      end
      im.SameLine(secondColumn)
      leftKind = nil
    else
      leftKind = setting.kind
    end
    drawSlider(setting, width)
  end
end

local function drawAlignment(settings)
  widgets.section("WHEEL ALIGNMENT", texts.alignment)
  if widgets.button("Stock alignment", simpleTune_steering.hasAlignmentChanges()) then
    simpleTune_steering.resetAlignment()
    return
  end
  widgets.info(texts.stock)
  im.SameLine()
  widgets.mutedText("Letting go of a slider rebuilds the car on the spot.")
  local secondColumn = math.floor(im.GetContentRegionAvailWidth() / 2)
  local width = math.max(secondColumn - labelWidth * im.uiscale[0], narrowestSlider * im.uiscale[0])
  drawRows(settings, secondColumn, width)
  -- The car is rebuilt once, when the player lets go, not on every step of a drag.
  if not im.IsMouseDown(0) then simpleTune_steering.commit() end
end

local function drawParts(slots)
  widgets.section("PARTS", common.parts)
  if #slots == 0 then
    widgets.mutedText("The game has no other steering parts for this vehicle.")
    return
  end
  if widgets.button("Restore original steering", simpleTune_steering.hasChanges()) then
    simpleTune_steering.restoreOriginals()
    return
  end
  widgets.info(texts.restore)
  im.SameLine()
  widgets.mutedText("Choosing a part rebuilds the car on the spot.")
  local slot, option = slotTable.draw("simpleTuneSteering", slots, function(slot) return partInfo[slot.category] end)
  if slot then simpleTune_steering.fit(slot, option) end
end

function M.draw(state)
  local info = state.info
  if not info or not info.hasEngine then
    widgets.mutedText(info and "This vehicle has no engine." or "Waiting for the vehicle...")
    return
  end
  local settings = simpleTune_steering.getAlignment()
  if #settings > 0 then
    drawAlignment(settings)
  else
    widgets.section("WHEEL ALIGNMENT", texts.alignment)
    widgets.mutedText("The game has no alignment settings for this vehicle's suspension.")
  end
  local slots = simpleTune_steering.getSlots()
  if slots then
    drawParts(slots)
  else
    widgets.errorText("The steering parts could not be read. See the console for details.")
  end
end

return M
