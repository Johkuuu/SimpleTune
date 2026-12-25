-- SimpleTune: Dyno tab. The engine's power and torque over its revs, against the stock car.
-- Responsibility: put the page together. The curves come from dyno.lua, the figures above the
-- chart are in dynoPeaks.lua and the chart is in dynoChart.lua.

local M = {}

local im = ui_imgui
local dynoChart = require("simpleTune/ui/dynoChart")
local dynoPeaks = require("simpleTune/ui/dynoPeaks")
local shapes = require("simpleTune/ui/shapes")
local smoothRevs = require("simpleTune/ui/smoothRevs")
local texts = require("simpleTune/ui/infoTexts").dyno
local theme = require("simpleTune/ui/theme")
local warnings = require("simpleTune/ui/warnings")
local widgets = require("simpleTune/ui/widgets")

M.id = "dyno"
M.title = "Dyno"
M.group = "engine" -- the menu category, see tabGroups.lua
M.order = 32
M.needsLive = true -- reads state.live (see mainWindow.lua)

local lowestChart, highestChart = 155, 460 -- at the normal UI scale
local sampleWidth = 18 -- of the lines in the legend
local size = im.ImVec2(0, 0) -- reused, so that nothing is created per frame

-- A short piece of a line and what it stands for, as one item.
local function drawLegendEntry(label, lineColor, textColor)
  local corner, scale, height = im.GetCursorScreenPos(), theme.scale(), im.GetTextLineHeight()
  local x, y, width = corner.x, math.floor(corner.y + height / 2), sampleWidth * scale
  local drawList, labelX = im.GetWindowDrawList(), x + width + 8 * scale
  shapes.rect(drawList, x, y - scale, x + width, y + scale, lineColor, 0)
  shapes.text(drawList, labelX, corner.y, textColor, label)
  size.x, size.y = labelX - x + im.CalcTextSize(label).x, height
  im.Dummy(size)
end

-- One line under the chart, always as high, so that the chart never moves while driving.
local function drawLegend(state, beforeName)
  if warnings.drawBroken(state) then return end
  drawLegendEntry("Now", "text", "text")
  if beforeName then
    im.SameLine(0, 24 * theme.scale())
    drawLegendEntry(beforeName, "textFaint", "muted")
  end
  widgets.info(texts.chart)
end

-- The chart takes what the page has left above the legend.
local function getChartHeight()
  local scale = theme.scale()
  local free = im.GetContentRegionAvail().y - im.GetTextLineHeight() - 14 * scale
  return math.max(math.min(free, highestChart * scale), lowestChart * scale)
end

-- The engine's revs, 0 while it is off, or nil while the car does not send them.
local function getRevs(live)
  return smoothRevs.get(live) or (live and live.rpm == 0 and 0) or nil
end

function M.draw(state)
  local info = state.info
  if not info or not info.hasEngine then
    widgets.mutedText("Enter a vehicle with an engine or electric motors to see its curves.")
    return
  end
  local now = simpleTune_dyno.getNow(state)
  if not now then
    widgets.mutedText("The game has no torque curve for this vehicle's engine.")
    return
  end
  local before, isOriginal = simpleTune_dyno.getBefore(state)
  local beforeName = before and (isOriginal and "Stock car" or "Without tune")
  dynoPeaks.draw(now, before)
  dynoChart.draw(now, before, beforeName, getRevs(state.live), getChartHeight())
  drawLegend(state, beforeName)
end

return M
