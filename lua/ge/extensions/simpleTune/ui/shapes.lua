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

-- An outline of one pixel.
function M.outline(drawList, x1, y1, x2, y2, color, rounding)
  cornerA.x, cornerA.y, cornerB.x, cornerB.y = x1, y1, x2, y2
  im.ImDrawList_AddRect(drawList, cornerA, cornerB, u32[color], rounding, 0, 1)
end

function M.circle(drawList, x, y, radius, color)
  cornerA.x, cornerA.y = x, y
  im.ImDrawList_AddCircleFilled(drawList, cornerA, radius, u32[color])
end

function M.text(drawList, x, y, color, text)
  cornerA.x, cornerA.y = x, y
  im.ImDrawList_AddText1(drawList, cornerA, u32[color], text)
end

-- A slider drawn flat: a thin track that is filled up to the handle. fraction goes
-- from 0 to 1. ImGui's own slider is put on top without anything visible, so it only
-- takes the mouse. grabSize is the width ImGui gives its handle.
function M.sliderTrack(x, y, width, height, fraction, grabSize, isLit)
  local drawList, scale = im.GetWindowDrawList(), theme.scale()
  local trackTop = math.floor(y + height / 2 - 2 * scale)
  local trackBottom = trackTop + 4 * scale
  local handle = math.floor(x + 2 * scale + grabSize / 2 + fraction * (width - 4 * scale - grabSize))
  local color = isLit and "accentHover" or "accent"
  M.rect(drawList, x, trackTop, x + width, trackBottom, "control", 2 * scale)
  if handle > x then M.rect(drawList, x, trackTop, handle, trackBottom, color, 2 * scale) end
  M.rect(drawList, handle - 3 * scale, y + 3 * scale, handle + 3 * scale, y + height - 3 * scale, color, 2 * scale)
end

-- A switch that slides to the right when it is on.
function M.toggle(x, y, width, height, isOn, isHovered)
  local drawList, radius = im.GetWindowDrawList(), height / 2
  M.rect(drawList, x, y, x + width, y + height, isOn and "accent" or (isHovered and "controlHover" or "control"), radius)
  M.circle(drawList, isOn and x + width - radius or x + radius, y + radius, radius - 3 * theme.scale(), isOn and "onAccent" or "muted")
end

-- Bold text that stands on the same baseline as normal text on its line. color is
-- the name of a color. rightEdge puts it on the line of the item before it, ending there.
function M.boldText(text, color, rightEdge)
  local normalHeight = im.GetTextLineHeight()
  theme.pushBoldFont()
  local textSize = im.CalcTextSize(text)
  if rightEdge then im.SameLine(rightEdge - textSize.x) end
  local position = im.GetCursorScreenPos()
  M.text(im.GetWindowDrawList(), position.x, position.y - (textSize.y - normalHeight) * theme.baselineShare, color or "text", text)
  theme.popBoldFont()
  cornerA.x, cornerA.y = textSize.x, normalHeight
  im.Dummy(cornerA)
end

-- Where the three sliders of the logo stand: the height of the track and the place of
-- the handle, as shares of the logo's size. The middle one is in the accent color.
local logoSliders = {{0.344, 0.62}, {0.5, 0.38, true}, {0.656, 0.55}}

-- The SimpleTune logo, drawn flat so that it is sharp at every size. The image files
-- are in the mod's art folder.
function M.logo(drawList, x, y, logoSize)
  M.rect(drawList, x, y, x + logoSize, y + logoSize, "background", logoSize * 0.19)
  M.outline(drawList, x, y, x + logoSize, y + logoSize, "border", logoSize * 0.19)
  local left, right = x + logoSize * 0.235, x + logoSize * 0.765
  local half = math.max(logoSize * 0.016, 0.75) -- half the thickness of a track
  local handleWidth, handleHeight = math.max(logoSize * 0.022, 1), logoSize * 0.055
  for _, slider in ipairs(logoSliders) do
    local trackY, handleX = math.floor(y + logoSize * slider[1]) + 0.5, math.floor(x + logoSize * slider[2])
    M.rect(drawList, left, trackY - half, right, trackY + half, "controlActive", half)
    M.rect(drawList, left, trackY - half, handleX, trackY + half, slider[3] and "accent" or "muted", half)
    M.rect(drawList, handleX - handleWidth, trackY - handleHeight, handleX + handleWidth, trackY + handleHeight, slider[3] and "accent" or "text", 1)
  end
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
