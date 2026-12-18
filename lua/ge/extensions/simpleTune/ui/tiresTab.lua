-- SimpleTune: Tires & Grip tab. Sliders that work while driving, tire types for all
-- wheels at once, and one dropdown per set of wheels and tires.

local M = {}

local im = ui_imgui
local settingSliders = require("simpleTune/ui/settingSliders")
local slotTable = require("simpleTune/ui/slotTable")
local infoTexts = require("simpleTune/ui/infoTexts")
local partInfo = require("simpleTune/ui/partInfo").tires
local segments = require("simpleTune/ui/segments")
local widgets = require("simpleTune/ui/widgets")

M.id = "tires"
M.title = "Tires & Grip"
M.group = "handling" -- the menu category, see tabGroups.lua
M.order = 27

local texts, common = infoTexts.tires, infoTexts.common

local pressureDisplay = {unit = "pressure"} -- made once, see settingSliders.lua

local function drawSliders()
  local settings, ranges = simpleTune_tireTuner.getSettings(), simpleTune_tireTuner.getRanges()
  if not settings or not ranges or tableIsEmpty(ranges) then return end
  widgets.section("GRIP")
  settingSliders.drawAxleRow(simpleTune_tireTuner, ranges, "grip", "grip", "%.0f %%", texts.grip, 100)
  settingSliders.drawAxleRow(simpleTune_tireTuner, ranges, "pressure", "pressure", pressureDisplay, texts.pressure)
  if widgets.button("Stock grip", not tableIsEmpty(settings)) then simpleTune_tireTuner.reset() end
  widgets.info(texts.stockGrip)
end

local function getTypeHint(tireType)
  local lines = {tireType.hint}
  for _, fit in ipairs(tireType.fits) do table.insert(lines, fit.slot.label .. ": " .. fit.option.name) end
  for _, slot in ipairs(tireType.missing) do table.insert(lines, slot.label .. ": no such tire for these wheels") end
  return table.concat(lines, "\n")
end

local typeLabels = setmetatable({}, {__mode = "k"}) -- tire type -> segment label, made once per list

-- Some types only exist for one axle, for example drag tires for the rear.
local function makeTypeLabel(tireType)
  if #tireType.missing == 0 or #tireType.fits > 1 then return tireType.label .. "##tireType" end
  return string.format("%s (%s)##tireType", tireType.label, tireType.fits[1].slot.label)
end

local function getTypeLabel(tireType)
  typeLabels[tireType] = typeLabels[tireType] or makeTypeLabel(tireType)
  return typeLabels[tireType]
end

-- Returns the type the player picked, if any.
local function drawTypes()
  local tireTypes = simpleTune_tires.getTypes()
  if #tireTypes < 2 then return nil end
  local picked
  im.AlignTextToFramePadding()
  widgets.mutedText("Tire type:")
  local width = 0
  for _, tireType in ipairs(tireTypes) do width = width + segments.width(getTypeLabel(tireType)) end
  im.SameLine()
  segments.begin(width, "control")
  for i, tireType in ipairs(tireTypes) do
    if i > 1 then im.SameLine(0, 0) end
    local isFitted = simpleTune_tires.isTypeFitted(tireType)
    if segments.segment(getTypeLabel(tireType), isFitted) and not isFitted then picked = tireType end
    if im.IsItemHovered() then widgets.showTooltip(getTypeHint(tireType)) end -- only made when it is shown
  end
  widgets.info(texts.types)
  return picked
end

local function drawParts(slots)
  widgets.section("WHEELS AND TIRES", common.parts)
  if #slots == 0 then
    widgets.mutedText("The game has no other wheels or tires for this vehicle.")
    return
  end
  local tireType = drawTypes()
  if tireType then
    simpleTune_tires.fitType(tireType)
    return
  end
  if widgets.button("Restore original wheels and tires", simpleTune_tires.hasChanges()) then
    simpleTune_tires.restoreOriginals()
    return
  end
  widgets.info(texts.restore)
  im.SameLine()
  widgets.mutedText("Choosing a part rebuilds the car on the spot.")
  local slot, option = slotTable.draw("simpleTuneTires", slots, function(slot) return partInfo[slot.category] end)
  if slot then simpleTune_tires.fit(slot, option) end
end

function M.draw(state)
  local info = state.info
  if not info then -- works without an engine too, for example on a trailer
    widgets.mutedText("Waiting for the vehicle...")
    return
  end
  drawSliders()
  local slots = simpleTune_tires.getSlots()
  if slots then
    drawParts(slots)
  else
    widgets.errorText("The wheels and tires could not be read. See the console for details.")
  end
end

return M
