-- SimpleTune: one round gauge of the Live Data page.
-- Responsibility: draw a gauge with its value and unit inside and its title under it,
-- and lay several of them out in rows that fit the window.

local M = {}

local im = ui_imgui
local shapes = require("simpleTune/ui/shapes")
local theme = require("simpleTune/ui/theme")

local cellWidth, radius, thickness = 128, 44, 7
local spacing = 10 -- the window's item spacing, see theme.lua
local size = im.ImVec2(0, 0) -- reused, so that nothing is created per frame
local column, columns = 0, 1

-- Starts a new group of gauges at the cursor.
function M.beginRow()
  local scale = theme.scale()
  local width, gap = cellWidth * scale, spacing * scale
  columns = math.max(1, math.floor((im.GetContentRegionAvailWidth() + gap) / (width + gap)))
  column = 0
end

-- fraction: how full the ring is, from 0 to 1. color: a color name of the theme.
-- valueText and unitText stand inside the ring, title under it.
function M.draw(title, valueText, unitText, fraction, color)
  if column > 0 and column < columns then im.SameLine() end
  if column >= columns then column = 0 end
  column = column + 1

  local scale, lineHeight = theme.scale(), im.GetTextLineHeight()
  local ringRadius = radius * scale
  local position, drawList = im.GetCursorScreenPos(), im.GetWindowDrawList()
  size.x, size.y = cellWidth * scale, ringRadius * 2 + lineHeight + 12 * scale
  im.Dummy(size)

  local x, y = position.x + size.x / 2, position.y + ringRadius + 4 * scale
  shapes.gauge(x, y, ringRadius, thickness * scale, math.min(math.max(fraction, 0), 1), color)
  theme.pushBoldFont()
  shapes.text(drawList, x - im.CalcTextSize(valueText).x / 2, y - im.GetTextLineHeight() / 2 - 3 * scale, "text", valueText)
  theme.popBoldFont()
  shapes.text(drawList, x - im.CalcTextSize(unitText).x / 2, y + ringRadius * 0.42, "muted", unitText)
  shapes.text(drawList, x - im.CalcTextSize(title).x / 2, y + ringRadius + 2 * scale, "text", title)
end

return M
