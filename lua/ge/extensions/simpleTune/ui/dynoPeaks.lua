-- SimpleTune: the peak figures above the chart of the Dyno page.
-- Responsibility: show peak power on the left and peak torque on the right, each above its own
-- axis, with the change against the curve to compare with.

local M = {}

local im = ui_imgui
local shapes = require("simpleTune/ui/shapes")
local theme = require("simpleTune/ui/theme")

local numberScale = 1.3 -- the size of the numbers, compared with normal text; as in header.lua
local gap = 6 -- between the texts of a figure
local rpmRounding = 50 -- the peak of a curve is flat, so more exact revs say nothing

local size = im.ImVec2(0, 0) -- reused, so that nothing is created per frame
local figures = {} -- see getFigures

local function makeFigure(title, color, kind, key, now, before)
  local units = simpleTune_units
  local rpm = math.floor(now[key .. "RPM"] / rpmRounding + 0.5) * rpmRounding
  return {title = title, color = color, number = string.format("%.0f", units.toShown(kind, now[key])),
    unit = units.get(kind).label, change = before and units.text(kind, now[key] - before[key], true) or "",
    revs = string.format("at %.0f RPM", rpm)}
end

-- Both figures, only made again when a curve or a unit changes.
local function getFigures(now, before)
  local revision = simpleTune_units.revision()
  if figures.now ~= now or figures.before ~= before or figures.revision ~= revision then
    figures = {now = now, before = before, revision = revision,
      power = makeFigure("Power", "accent", "power", "peakPower", now, before),
      torque = makeFigure("Torque", "text", "torque", "peakTorque", now, before)}
  end
  return figures
end

local function getNumberSize(number)
  theme.pushBoldFont(numberScale)
  local numberSize = im.CalcTextSize(number)
  theme.popBoldFont()
  return numberSize.x, numberSize.y
end

-- "Power 285 hp +95 hp" on one baseline, and the revs below it. right: the figure ends there,
-- otherwise it starts at x. Returns the height of the first line.
local function drawFigure(figure, x, y, right)
  local drawList, space = im.GetWindowDrawList(), gap * theme.scale()
  local titleWidth, unitWidth = im.CalcTextSize(figure.title).x, im.CalcTextSize(figure.unit).x
  local changeWidth = im.CalcTextSize(figure.change).x
  local numberWidth, height = getNumberSize(figure.number)
  if right then
    x = right - titleWidth - numberWidth - unitWidth - space * 2 - (changeWidth > 0 and changeWidth + space * 2 or 0)
  end
  local textY = y + (height - im.GetTextLineHeight()) * theme.baselineShare
  local revsX = right and right - im.CalcTextSize(figure.revs).x or x
  shapes.text(drawList, revsX, y + height, "muted", figure.revs)
  shapes.text(drawList, x, textY, figure.color, figure.title)
  x = x + titleWidth + space
  theme.pushBoldFont(numberScale)
  shapes.text(drawList, x, y, "text", figure.number)
  theme.popBoldFont()
  x = x + numberWidth + space
  shapes.text(drawList, x, textY, "muted", figure.unit)
  if changeWidth > 0 then shapes.text(drawList, x + unitWidth + space * 2, textY, "text", figure.change) end
  return height
end

-- now, before: see dyno.lua. before may be nil.
function M.draw(now, before)
  local shown, corner = getFigures(now, before), im.GetCursorScreenPos()
  local x, y, width = corner.x, corner.y, im.GetContentRegionAvailWidth()
  local height = drawFigure(shown.power, x, y)
  drawFigure(shown.torque, x, y, x + width)
  size.x, size.y = width, height + im.GetTextLineHeight()
  im.Dummy(size)
end

return M
