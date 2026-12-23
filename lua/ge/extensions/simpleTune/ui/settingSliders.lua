-- SimpleTune: sliders for the settings of a tuner made with liveTuner.lua, in two columns.

local M = {}

local im = ui_imgui
local widgets = require("simpleTune/ui/widgets")
local theme = require("simpleTune/ui/theme")

local columnGap = 28 -- between the two columns
local narrowestSlider = 90

-- slider: {name, label, display, info, scale}. display is either a number format, then
-- the value is multiplied with scale to show it and is rounded to whole steps, or
-- {unit, signed}: the kind of unit (see units.lua) the value is shown in.
local function drawSlider(tuner, slider, range, width)
  local current = tuner.getSettings()[slider.name] or range.stock
  im.SetNextItemWidth(width)
  local display = slider.display
  if type(display) == "table" then
    local units = simpleTune_units
    local kind, unit = display.unit, units.get(display.unit)
    local value = widgets.slider(slider.label, current * unit.factor, range.min * unit.factor, range.max * unit.factor,
      display.signed and unit.signedFormat or unit.format, slider.info)
    if value then tuner.change({[slider.name] = units.fromSlider(kind, value, range)}) end
    return
  end
  local scale = slider.scale or 1
  local value = widgets.slider(slider.label, current * scale, range.min * scale, range.max * scale, display, slider.info)
  if value then tuner.change({[slider.name] = math.floor(value + 0.5) / scale}) end
end

-- Draws one or two sliders next to each other. Those the vehicle doesn't have are left out.
-- The two columns share the width of the window.
function M.drawRow(tuner, ranges, left, right)
  local secondColumn = math.floor(im.GetContentRegionAvailWidth() / 2)
  local width = math.max(secondColumn - columnGap * theme.scale(), narrowestSlider * theme.scale())
  local hasLeft = left and ranges[left.name]
  local top = im.GetCursorPosY()
  if hasLeft then drawSlider(tuner, left, ranges[left.name], width) end
  if not right or not ranges[right.name] then return end
  if hasLeft then
    im.SetCursorPosX(secondColumn)
    im.SetCursorPosY(top) -- level with the left one
  end
  drawSlider(tuner, right, ranges[right.name], width)
end

local axleRows = {} -- setting name -> {label, front, rear}, made once instead of every frame

-- A row for a setting with a front and a rear value.
function M.drawAxleRow(tuner, ranges, name, label, display, info, scale)
  local row = axleRows[name]
  if not row or row.label ~= label or row.front.display ~= display or row.front.info ~= info then
    row = {label = label,
      front = {name = name .. "Front", label = "Front " .. label, display = display, info = info, scale = scale},
      rear = {name = name .. "Rear", label = "Rear " .. label, display = display, info = info, scale = scale}}
    axleRows[name] = row
  end
  M.drawRow(tuner, ranges, row.front, row.rear)
end

return M
