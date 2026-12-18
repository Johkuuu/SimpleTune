-- SimpleTune: segmented controls, for choosing one of a few options that sit side by
-- side in one container without gaps.

local M = {}

local im = ui_imgui
local shapes = require("simpleTune/ui/shapes")
local theme = require("simpleTune/ui/theme")

local size = im.ImVec2(0, 0) -- reused, so that nothing is created per frame
local ids = {} -- label -> ImGui id
local sidePadding = 12

-- The width a segment takes. What follows "##" in a label is not shown.
function M.width(label)
  return im.CalcTextSize(label, nil, true).x + sidePadding * 2 * theme.scale()
end

-- The container behind the segments that follow. width is that of all of them, color
-- the name of the container's color.
function M.begin(width, color)
  local position, height = im.GetCursorScreenPos(), im.GetFrameHeight()
  local drawList, rounding = im.GetWindowDrawList(), 4 * theme.scale()
  shapes.rect(drawList, position.x, position.y, position.x + width, position.y + height, color, rounding)
  shapes.outline(drawList, position.x, position.y, position.x + width, position.y + height, "border", rounding)
end

-- One segment. Put im.SameLine(0, 0) between two of them. Returns true when the
-- player clicks it.
function M.segment(label, isChosen)
  ids[label] = ids[label] or "##simpleTuneSegment" .. label
  local position, scale = im.GetCursorScreenPos(), theme.scale()
  size.x, size.y = M.width(label), im.GetFrameHeight()
  local clicked = im.InvisibleButton(ids[label], size)
  local isHovered, drawList = im.IsItemHovered(), im.GetWindowDrawList()
  if isChosen then
    local inset = 2 * scale
    shapes.rect(drawList, position.x + inset, position.y + inset, position.x + size.x - inset, position.y + size.y - inset, "controlActive", 3 * scale)
  end
  local textY = position.y + (size.y - im.GetTextLineHeight()) / 2
  local hiddenFrom = label:find("##", 1, true)
  shapes.text(drawList, position.x + sidePadding * scale, textY, (isChosen or isHovered) and "text" or "muted",
    hiddenFrom and label:sub(1, hiddenFrom - 1) or label)
  return clicked
end

-- options: list of tables with an id and their text under labelKey ("label" if not
-- given). Returns the id the player picked, otherwise nil.
function M.choice(options, currentId, labelKey, color)
  labelKey = labelKey or "label"
  local picked, width = nil, 0
  for _, option in ipairs(options) do width = width + M.width(option[labelKey]) end
  M.begin(width, color or "control")
  for i, option in ipairs(options) do
    if i > 1 then im.SameLine(0, 0) end
    if M.segment(option[labelKey], option.id == currentId) then picked = option.id end
  end
  return picked
end

return M
