-- SimpleTune: the slider of a setting, drawn flat in two rows: the name and the value,
-- and below them the track.

local M = {}

local im = ui_imgui
local infoCard = require("simpleTune/ui/infoCard")
local shapes = require("simpleTune/ui/shapes")
local theme = require("simpleTune/ui/theme")

local sliderIds = {} -- label -> ImGui id
local shownValues = {} -- label -> {value, display, number, unit}

-- The number and its unit as two texts, only made again when the value changes.
local function getShown(label, value, display)
  local shown = shownValues[label]
  if not shown then shown = {} shownValues[label] = shown end
  if shown.value ~= value or shown.display ~= display then
    shown.value, shown.display = value, display
    local text = simpleTune_units.format(display, value)
    local number, unit = text:match("^([%+%-]?[%d%.,]+)%s*(.*)$")
    shown.number, shown.unit = number or text, unit or ""
  end
  return shown
end

local sliderValue = im.FloatPtr(0)

-- A setting in two rows: its name and its value, and below them the slider.
-- Returns the new value while the player drags, otherwise nil. Display is the
-- number format, for example "%.0f RPM". info adds an info icon behind the name.
-- The width comes from the item width, as for ImGui's own sliders.
function M.draw(label, value, minimum, maximum, display, info)
  local width, scale = im.CalcItemWidth(), theme.scale()
  local shown = getShown(label, value, display)
  sliderIds[label] = sliderIds[label] or "##simpleTuneSlider" .. label
  im.BeginGroup()
  local visibleEnd = label:find("##", 1, true)
  im.TextUnformatted(visibleEnd and label:sub(1, visibleEnd - 1) or label)
  infoCard.icon(info)
  local unitWidth = shown.unit ~= "" and im.CalcTextSize(shown.unit).x + 4 * scale or 0
  shapes.boldText(shown.number, "text", width - unitWidth)
  if unitWidth > 0 then
    im.SameLine(0, 4 * scale)
    im.PushStyleColor2(im.Col_Text, theme.colors.muted)
    im.TextUnformatted(shown.unit)
    im.PopStyleColor()
  end

  local position, range = im.GetCursorScreenPos(), maximum - minimum
  local fraction = range ~= 0 and math.min(math.max((value - minimum) / range, 0), 1) or 0
  local height = im.GetFrameHeight()
  im.PushStyleColor2(im.Col_FrameBg, theme.colors.clear)
  im.PushStyleColor2(im.Col_FrameBgHovered, theme.colors.clear)
  im.PushStyleColor2(im.Col_FrameBgActive, theme.colors.clear)
  im.PushStyleColor2(im.Col_SliderGrab, theme.colors.clear)
  im.PushStyleColor2(im.Col_SliderGrabActive, theme.colors.clear)
  im.PushStyleVar1(im.StyleVar_FrameBorderSize, 0)
  sliderValue[0] = value
  im.SetNextItemWidth(width)
  local changed = im.SliderFloat(sliderIds[label], sliderValue, minimum, maximum, "")
  im.PopStyleVar()
  im.PopStyleColor(5)
  shapes.sliderTrack(position.x, position.y, width, height, fraction, theme.grabSize * scale, im.IsItemHovered() or im.IsItemActive())
  im.EndGroup()
  if changed then return sliderValue[0] end
end

return M
