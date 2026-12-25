-- SimpleTune: the chart of the Dyno page. Power belongs to the left axis and torque to the
-- right one, as on a dyno sheet. The curves to compare with are drawn faint, behind the others.
-- Responsibility: draw the chart, the engine's revs on it, and the numbers under the mouse.

local M = {}

local im = ui_imgui
local dynoAxes = require("simpleTune/ui/dynoAxes")
local dynoCurves = require("simpleTune/dynoCurves")
local shapes = require("simpleTune/ui/shapes")
local theme = require("simpleTune/ui/theme")
local widgets = require("simpleTune/ui/widgets")

local readAt = dynoCurves.readAt
local rpmStep = 50 -- the numbers under the mouse are read at round RPM
local stoppedShare = 0.5 -- of the idle speed; an idling engine's revs waver around it, and below this it is off or stalls
local restingTime = 4 -- seconds after which a mouse left on the chart no longer covers it with its numbers

-- Reused, so that nothing is created per frame.
local size, point = im.ImVec2(0, 0), im.ImVec2(0, 0)
local area = {left = 0, top = 0, right = 0, bottom = 0} -- between the axes
local reading = {} -- the numbers under the mouse and their text
local mouse = {x = 0, y = 0, rested = 0}

local function drawGrid(drawList, axes, scale)
  local lineHeight, gap = im.GetTextLineHeight(), 8 * scale
  for row = 0, dynoAxes.rows do
    local y = math.floor(area.bottom - (area.bottom - area.top) * row / dynoAxes.rows)
    shapes.rect(drawList, area.left, y, area.right, y + 1, "border", 0)
    local label = axes.power.labels[row]
    shapes.text(drawList, area.left - gap - im.CalcTextSize(label).x, y - lineHeight / 2, "accent", label)
    shapes.text(drawList, area.right + gap, y - lineHeight / 2, "text", axes.torque.labels[row])
  end
  for _, column in ipairs(axes.columns) do
    local x = math.floor(area.left + (area.right - area.left) * column.share)
    shapes.rect(drawList, x, area.top, x + 1, area.bottom, "border", 0)
    shapes.text(drawList, x - im.CalcTextSize(column.label).x / 2, area.bottom + gap, "muted", column.label)
  end
end

local function getX(axes, rpm)
  return area.left + (area.right - area.left) * (rpm - axes.firstRPM) / (axes.lastRPM - axes.firstRPM)
end

local function getY(side, value) return area.bottom - (area.bottom - area.top) * value * side.factor end

-- Tells what the left edge of the chart is. The number of its RPM stands below it, as for every column.
local function drawIdleMark(drawList, axes, scale)
  if axes.firstRPM <= 0 then return end -- electric motors
  shapes.rect(drawList, area.left, area.top, area.left + 2 * scale, area.top + im.GetTextLineHeight() + 4 * scale, "muted", 0)
  shapes.text(drawList, area.left + 8 * scale, area.top + 3 * scale, "muted", "idle")
end

local function addToPath(drawList, axes, side, rpm, value)
  point.x, point.y = getX(axes, rpm), getY(side, value)
  im.ImDrawList_PathLineTo(drawList, point)
end

local function drawCurve(drawList, axes, curve, key, color, thickness)
  local side, values, first = axes[key], curve[key], axes.firstRPM
  -- An engine to compare with that idles at lower revs: its line begins at the edge of the chart.
  local atEdge = curve.rpm[1] < first and readAt(curve, key, first)
  if atEdge then addToPath(drawList, axes, side, first, atEdge) end
  for i = 1, curve.count do
    if curve.rpm[i] >= first then addToPath(drawList, axes, side, curve.rpm[i], values[i]) end
  end
  im.ImDrawList_PathStroke(drawList, theme.u32[color], 0, thickness)
end

-- A line across the chart at an RPM, or at the left edge for less than the chart shows, with a dot
-- where it meets each of the two curves.
local function drawMarker(drawList, axes, curve, rpm, color, scale)
  local x = getX(axes, math.max(rpm, axes.firstRPM))
  shapes.rect(drawList, x - 0.5, area.top, x + 0.5, area.bottom, color, 0)
  local torque, power = readAt(curve, "torque", rpm), readAt(curve, "power", rpm)
  if torque then shapes.circle(drawList, x, getY(axes.torque, torque), 4 * scale, "text") end
  if power then shapes.circle(drawList, x, getY(axes.power, power), 4 * scale, "accent") end
end

local function describe(title, kind, now, before, beforeName)
  local units = simpleTune_units
  local text = title .. (now and units.text(kind, now) or widgets.unavailable)
  if not beforeName then return text end
  return string.format("%s (%s: %s)", text, beforeName, before and units.text(kind, before) or widgets.unavailable)
end

-- The numbers at an RPM, only read again when the mouse has moved on or a curve has changed.
local function getReading(axes, now, before, rpm, beforeName)
  if reading.axes ~= axes or reading.rpm ~= rpm then
    reading.axes, reading.rpm = axes, rpm
    reading.text = string.format("%.0f RPM\n", rpm)
      .. describe("Power: ", "power", readAt(now, "power", rpm), before and readAt(before, "power", rpm), before and beforeName) .. "\n"
      .. describe("Torque: ", "torque", readAt(now, "torque", rpm), before and readAt(before, "torque", rpm), before and beforeName)
  end
  return reading.text
end

-- True while the mouse is in use, and not just left lying on the chart by somebody who drives.
local function isMouseInUse()
  local position = im.GetMousePos()
  if position.x ~= mouse.x or position.y ~= mouse.y then
    mouse.x, mouse.y, mouse.rested = position.x, position.y, 0
  end
  mouse.rested = mouse.rested + im.GetIO().DeltaTime
  return mouse.rested < restingTime
end

local function drawReading(drawList, axes, now, before, beforeName, scale)
  local share = (mouse.x - area.left) / (area.right - area.left)
  if share < 0 or share > 1 then return end
  local rpm = axes.firstRPM + share * (axes.lastRPM - axes.firstRPM)
  rpm = math.max(axes.firstRPM, math.min(math.floor(rpm / rpmStep + 0.5) * rpmStep, axes.lastRPM))
  drawMarker(drawList, axes, now, rpm, "muted", scale)
  widgets.showTooltip(getReading(axes, now, before, rpm, beforeName))
end

local function drawRevs(drawList, axes, now, rpm, scale)
  if rpm <= 0 and axes.firstRPM <= 0 then return end -- a car with electric motors stands still
  rpm = math.min(rpm, now.rpm[now.count]) -- a limiter lets the revs go a little too far
  if rpm > now.rpm[1] * stoppedShare then rpm = math.max(rpm, now.rpm[1]) end
  drawMarker(drawList, axes, now, rpm, "disabled", scale)
end

-- now, before, beforeName: the curves (see dyno.lua) and what the second one is; both may be
-- nil. rpm: the engine's revs now (0 while it is off), or nil. As wide as the page.
function M.draw(now, before, beforeName, rpm, height)
  local axes, scale = dynoAxes.get(now, before), theme.scale()
  local drawList, corner, lineHeight = im.GetWindowDrawList(), im.GetCursorScreenPos(), im.GetTextLineHeight()
  local x, y, width, gap = corner.x, corner.y, im.GetContentRegionAvailWidth(), 8 * scale
  size.x, size.y = width, height
  im.InvisibleButton("##simpleTuneDynoChart", size)
  local isRead = im.IsItemHovered() and isMouseInUse()

  local unitWidth = im.CalcTextSize("RPM").x + im.CalcTextSize(axes.columns[1].label).x / 2 -- side by side under the axis
  area.left = x + math.max(im.CalcTextSize(axes.power.labels[dynoAxes.rows]).x + gap * 2, unitWidth + gap)
  area.right = x + width - im.CalcTextSize(axes.torque.labels[dynoAxes.rows]).x - gap * 2
  area.top, area.bottom = y + lineHeight / 2, y + height - lineHeight - gap
  drawGrid(drawList, axes, scale)
  drawIdleMark(drawList, axes, scale)
  shapes.text(drawList, x, area.bottom + gap, "muted", "RPM")
  if before then
    drawCurve(drawList, axes, before, "torque", "textFaint", 2 * scale)
    drawCurve(drawList, axes, before, "power", "accentFaint", 2 * scale)
  end
  drawCurve(drawList, axes, now, "torque", "text", 2.5 * scale)
  drawCurve(drawList, axes, now, "power", "accent", 2.5 * scale)
  if isRead then
    drawReading(drawList, axes, now, before, beforeName, scale)
  elseif rpm then
    drawRevs(drawList, axes, now, rpm, scale)
  end
end

return M
