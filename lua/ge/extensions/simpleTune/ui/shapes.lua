-- SimpleTune: shapes drawn straight onto the window, for the parts of the look that
-- ImGui's own widgets don't offer. Each one is a handful of draw calls, and the two
-- corner points are reused so that nothing is created per frame.

local M = {}

local im = ui_imgui
local theme = require("simpleTune/ui/theme")

local u32 = theme.u32
local cornerA, cornerB = im.ImVec2(0, 0), im.ImVec2(0, 0)
local gaugeStart, gaugeSweep = math.pi * 0.75, math.pi * 1.5 -- open at the bottom

function M.rect(drawList, x1, y1, x2, y2, color, rounding, flags)
  cornerA.x, cornerA.y, cornerB.x, cornerB.y = x1, y1, x2, y2
  im.ImDrawList_AddRectFilled(drawList, cornerA, cornerB, u32[color], rounding, flags)
end

-- Fades from one color on the left to another on the right. Has square corners.
function M.gradient(drawList, x1, y1, x2, y2, leftColor, rightColor)
  cornerA.x, cornerA.y, cornerB.x, cornerB.y = x1, y1, x2, y2
  local left, right = u32[leftColor], u32[rightColor]
  im.ImDrawList_AddRectFilledMultiColor(drawList, cornerA, cornerB, left, right, right, left)
end

function M.circle(drawList, x, y, radius, color)
  cornerA.x, cornerA.y = x, y
  im.ImDrawList_AddCircleFilled(drawList, cornerA, radius, u32[color])
end

function M.text(drawList, x, y, color, text)
  cornerA.x, cornerA.y = x, y
  im.ImDrawList_AddText1(drawList, cornerA, u32[color], text)
end

-- The background of a slider: a dark track that is filled up to the handle.
-- fraction goes from 0 to 1. The slider itself is drawn on top without a background
-- and without its own handle, which would hide the number in the middle.
function M.sliderTrack(x, y, width, height, fraction, rounding, grabSize)
  local drawList = im.GetWindowDrawList()
  M.rect(drawList, x, y, x + width, y + height, "control", rounding)
  local handle = x + 2 + grabSize / 2 + fraction * (width - 4 - grabSize)
  M.rect(drawList, x, y, x + rounding * 2, y + height, "purple", rounding, im.ImDrawFlags_RoundCornersLeft)
  if handle > x + rounding then M.gradient(drawList, x + rounding, y, handle, y + height, "purple", "pink") end
  -- Light pink, not white, so the white number stays readable where it crosses the handle.
  M.rect(drawList, handle - 2, y + 3, handle + 2, y + height - 3, "pinkLight", 2)
end

-- A switch that slides to the right when it is on.
function M.toggle(x, y, width, height, isOn, isHovered)
  local drawList, radius = im.GetWindowDrawList(), height / 2
  M.rect(drawList, x, y, x + width, y + height, isOn and "cyan" or (isHovered and "controlHover" or "control"), radius)
  M.circle(drawList, isOn and x + width - radius or x + radius, y + radius, radius - 3, isOn and "text" or "muted")
end

-- A rounded label for a number that matters. Takes up space like a text does.
function M.pill(text, color)
  local size, position = im.CalcTextSize(text), im.GetCursorScreenPos()
  local width, height = size.x + 16, size.y + 2
  local drawList = im.GetWindowDrawList()
  M.rect(drawList, position.x, position.y, position.x + width, position.y + height, color, height / 2)
  M.text(drawList, position.x + 8, position.y + 1, "onAccent", text)
  cornerA.x, cornerA.y = width, height
  im.Dummy(cornerA)
end

-- A round gauge that fills clockwise. fraction goes from 0 to 1.
function M.gauge(x, y, radius, thickness, fraction, color)
  local drawList = im.GetWindowDrawList()
  cornerA.x, cornerA.y = x, y
  im.ImDrawList_PathArcTo(drawList, cornerA, radius, gaugeStart, gaugeStart + gaugeSweep, 32)
  im.ImDrawList_PathStroke(drawList, u32.control, 0, thickness)
  if fraction <= 0.005 then return end
  im.ImDrawList_PathArcTo(drawList, cornerA, radius, gaugeStart, gaugeStart + gaugeSweep * fraction, 32)
  im.ImDrawList_PathStroke(drawList, u32[color], 0, thickness)
end

-- The line that follows a section's heading to the edge of the window.
function M.sectionLine()
  im.SameLine()
  local position, width = im.GetCursorScreenPos(), im.GetContentRegionAvailWidth()
  local y = position.y + im.GetTextLineHeight() / 2
  M.rect(im.GetWindowDrawList(), position.x, y, position.x + width, y + 1, "border", 0)
  im.NewLine()
end

return M
