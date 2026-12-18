-- SimpleTune: drawing one round gauge.
-- Responsibility: draw a gauge with its value and unit inside and its title under it,
-- either as a cell of the Live Data page (in rows that fit the window) or at any size
-- for a gauge pinned to the screen.

local M = {}

local im = ui_imgui
local shapes = require("simpleTune/ui/shapes")
local theme = require("simpleTune/ui/theme")

local cellWidth, radius, thickness = 128, 44, 7
local valueScale = 1.35 -- the value is the largest text of a gauge
local spacing = 10 -- the window's item spacing, see theme.lua
local size = im.ImVec2(0, 0) -- reused, so that nothing is created per frame
local column, columns = 0, 1
local cellIds = {} -- gauge key -> ImGui id

M.radius = radius -- at the normal UI scale

-- Draws a gauge around the center x, y. textScale makes the texts larger or smaller.
-- fraction: how full the ring is, from 0 to 1. color: a color name of the theme.
function M.drawRing(x, y, ringRadius, textScale, title, valueText, unitText, fraction, color)
  local drawList, scale = im.GetWindowDrawList(), theme.scale()
  shapes.gauge(x, y, ringRadius, thickness * ringRadius / radius, fraction, color)
  theme.pushBoldFont(textScale * valueScale)
  shapes.text(drawList, x - im.CalcTextSize(valueText).x / 2, y - im.GetTextLineHeight() / 2 - 4 * scale * textScale, "text", valueText)
  theme.popBoldFont()
  im.SetWindowFontScale(textScale)
  shapes.text(drawList, x - im.CalcTextSize(unitText).x / 2, y + ringRadius * 0.42, "muted", unitText)
  shapes.text(drawList, x - im.CalcTextSize(title).x / 2, y + ringRadius + 2 * scale * textScale, "text", title)
  im.SetWindowFontScale(1)
end

-- Starts a new group of gauges at the cursor.
function M.beginRow()
  local scale = theme.scale()
  local width, gap = cellWidth * scale, spacing * scale
  columns = math.max(1, math.floor((im.GetContentRegionAvailWidth() + gap) / (width + gap)))
  column = 0
end

-- A cell of the Live Data page. A pinned gauge gets a dot in the accent color.
-- Returns whether the player clicked it and whether the mouse is on it.
function M.drawCell(key, isPinned, title, valueText, unitText, fraction, color)
  if column > 0 and column < columns then im.SameLine() end
  if column >= columns then column = 0 end
  column = column + 1

  local scale = theme.scale()
  local ringRadius = radius * scale
  local position = im.GetCursorScreenPos()
  size.x, size.y = cellWidth * scale, ringRadius * 2 + im.GetTextLineHeight() + 12 * scale
  cellIds[key] = cellIds[key] or "##simpleTuneGauge" .. key
  local clicked = im.InvisibleButton(cellIds[key], size)
  local isHovered = im.IsItemHovered()
  local drawList = im.GetWindowDrawList()
  if isHovered then
    shapes.rect(drawList, position.x, position.y, position.x + size.x, position.y + size.y, "stripe", 6 * scale)
  end
  M.drawRing(position.x + size.x / 2, position.y + ringRadius + 4 * scale, ringRadius, 1, title, valueText, unitText, fraction, color)
  if isPinned then
    shapes.circle(drawList, position.x + size.x - 10 * scale, position.y + 10 * scale, 4 * scale, "accent")
  end
  return clicked, isHovered
end

return M
