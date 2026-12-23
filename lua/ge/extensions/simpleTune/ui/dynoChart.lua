-- SimpleTune: the chart of the Dyno page. Power belongs to the left axis and torque to the
-- right one, as on a dyno sheet. The curves to compare with are drawn faint, behind the others.
-- Dots are what the engine really made while the player drove at full throttle.
-- Responsibility: draw the chart, and show the numbers under the mouse.

local M = {}

local im = ui_imgui
local dynoAxes = require("simpleTune/ui/dynoAxes")
local shapes = require("simpleTune/ui/shapes")
local theme = require("simpleTune/ui/theme")
local widgets = require("simpleTune/ui/widgets")

local rpmStep = 50 -- the numbers under the mouse are read at round RPM

-- Reused, so that nothing is created per frame.
local size, point = im.ImVec2(0, 0), im.ImVec2(0, 0)
local area = {left = 0, top = 0, right = 0, bottom = 0} -- between the axes
local runText = {} -- the text about the run
local reading = {} -- the numbers under the mouse and their text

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

local function getRunText(run)
  if not run then return "Drive at full throttle for a real run" end
  local revision = simpleTune_units.revision()
  if runText.power ~= run.peakPower or runText.torque ~= run.peakTorque or runText.revision ~= revision then
    runText.power, runText.torque, runText.revision = run.peakPower, run.peakTorque, revision
    runText.text = string.format("Dots: driven, %s and %s", simpleTune_units.text("power", run.peakPower),
      simpleTune_units.text("torque", run.peakTorque))
  end
  return runText.text
end

-- The names of the side axes and a word about the run, on a line of their own above the chart.
local function drawTitles(axes, run, info)
  local corner, width = im.GetCursorScreenPos(), im.GetContentRegionAvailWidth()
  im.PushStyleColor2(im.Col_Text, theme.colors.accent)
  im.TextUnformatted(axes.power.title)
  im.PopStyleColor()
  widgets.info(info)
  local drawList, text = im.GetWindowDrawList(), getRunText(run)
  shapes.text(drawList, corner.x + width - im.CalcTextSize(axes.torque.title).x, corner.y, "text", axes.torque.title)
  shapes.text(drawList, corner.x + (width - im.CalcTextSize(text).x) / 2, corner.y, "muted", text)
end

local function getX(axes, rpm) return area.left + (area.right - area.left) * rpm / axes.lastRPM end
local function getY(side, value) return area.bottom - (area.bottom - area.top) * value * side.factor end

local function drawCurve(drawList, axes, curve, key, color, thickness)
  local side, values = axes[key], curve[key]
  for i = 1, curve.count do
    point.x, point.y = getX(axes, curve.rpm[i]), getY(side, values[i])
    im.ImDrawList_PathLineTo(drawList, point)
  end
  im.ImDrawList_PathStroke(drawList, theme.u32[color], 0, thickness)
end

local function drawRun(drawList, axes, run, key, color, radius)
  for place, value in pairs(run[key]) do
    local x, y = getX(axes, place * run.step), getY(axes[key], value)
    if x <= area.right and y >= area.top then shapes.circle(drawList, x, y, radius, color) end
  end
end

-- The value of a curve between its points. Nil where the engine does not run.
local function readAt(curve, key, rpm)
  if not curve or rpm < curve.rpm[1] then return nil end
  local values = curve[key]
  for i = 2, curve.count do
    local from, to = curve.rpm[i - 1], curve.rpm[i]
    if rpm <= to then return values[i - 1] + (values[i] - values[i - 1]) * (rpm - from) / (to - from) end
  end
end

local function describe(title, kind, now, before, hasBefore)
  local units = simpleTune_units
  local text = title .. (now and units.text(kind, now) or widgets.unavailable)
  return hasBefore and text .. ", before " .. (before and units.text(kind, before) or widgets.unavailable) or text
end

-- The numbers at an RPM, only read again when the mouse has moved on or a curve has changed.
local function getReading(axes, now, before, rpm)
  if reading.axes ~= axes or reading.rpm ~= rpm then
    reading.axes, reading.rpm = axes, rpm
    reading.power, reading.torque = readAt(now, "power", rpm), readAt(now, "torque", rpm)
    reading.text = string.format("%.0f RPM\n", rpm)
      .. describe("Power: ", "power", reading.power, readAt(before, "power", rpm), before) .. "\n"
      .. describe("Torque: ", "torque", reading.torque, readAt(before, "torque", rpm), before)
  end
  return reading
end

local function drawReading(drawList, axes, now, before, scale)
  local share = (im.GetMousePos().x - area.left) / (area.right - area.left)
  if share < 0 or share > 1 then return end
  local rpm = math.min(math.floor(share * axes.lastRPM / rpmStep + 0.5) * rpmStep, axes.lastRPM)
  local shown, x = getReading(axes, now, before, rpm), math.floor(getX(axes, rpm))
  shapes.rect(drawList, x, area.top, x + 1, area.bottom, "muted", 0)
  if shown.torque then shapes.circle(drawList, x, getY(axes.torque, shown.torque), 4 * scale, "text") end
  if shown.power then shapes.circle(drawList, x, getY(axes.power, shown.power), 4 * scale, "accent") end
  widgets.showTooltip(shown.text)
end

-- now, before, run: see dyno.lua. before and run may be nil. rpm: the engine's revs now, or
-- nil. info: for the icon beside the title. As wide as the page. height leaves out the titles.
function M.draw(now, before, run, rpm, height, info)
  local axes, scale = dynoAxes.get(now, before), theme.scale()
  drawTitles(axes, run, info)
  local drawList, corner, lineHeight = im.GetWindowDrawList(), im.GetCursorScreenPos(), im.GetTextLineHeight()
  local x, y, width, gap = corner.x, corner.y, im.GetContentRegionAvailWidth(), 8 * scale
  size.x, size.y = width, height
  im.InvisibleButton("##simpleTuneDynoChart", size)
  local isHovered = im.IsItemHovered()

  area.left = x + math.max(im.CalcTextSize(axes.power.labels[dynoAxes.rows]).x, im.CalcTextSize("RPM").x) + gap * 2
  area.right = x + width - im.CalcTextSize(axes.torque.labels[dynoAxes.rows]).x - gap * 2
  area.top, area.bottom = y + lineHeight / 2, y + height - lineHeight - gap
  drawGrid(drawList, axes, scale)
  shapes.text(drawList, x, area.bottom + gap, "muted", "RPM")
  if before then
    drawCurve(drawList, axes, before, "torque", "textFaint", 2 * scale)
    drawCurve(drawList, axes, before, "power", "accentFaint", 2 * scale)
  end
  if rpm and rpm > 0 and rpm <= axes.lastRPM and not isHovered then
    local rpmX = math.floor(getX(axes, rpm))
    shapes.rect(drawList, rpmX, area.top, rpmX + 1, area.bottom, "disabled", 0)
  end
  drawCurve(drawList, axes, now, "torque", "text", 2.5 * scale)
  drawCurve(drawList, axes, now, "power", "accent", 2.5 * scale)
  if run then
    drawRun(drawList, axes, run, "torque", "text", 2 * scale)
    drawRun(drawList, axes, run, "power", "accent", 2 * scale)
  end
  if isHovered then drawReading(drawList, axes, now, before, scale) end
end

return M
