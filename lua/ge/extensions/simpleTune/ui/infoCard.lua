-- SimpleTune: the small info icons and the card that opens when the mouse rests on one.
-- Responsibility: draw the icon, and fade the card in next to it without ever leaving
-- the SimpleTune window. The card takes no mouse input, so it can't get in the way.
--
-- info: {title, text, points = {{label, text}, ...}, note, tag}, see infoTexts.lua. A value
-- with a unit stands in the texts as "{length:0.02}" (see units.fillIn).
-- tag "live" marks a setting that works while driving, "rebuild" one that rebuilds the car.

local M = {}

local im = ui_imgui
local shapes = require("simpleTune/ui/shapes")
local theme = require("simpleTune/ui/theme")

local openDelay = 0.15 -- seconds the mouse has to rest on an icon, so passing over one shows nothing
local fadeInTime, fadeOutTime = 0.16, 0.1
local cardWidth, firstHeight = 330, 150
local baseEdge, baseGap, slide = 8, 10, 10 -- room to the window's edge, to the icon, and how far the card slides in (at scale 1)

local tags = {
  live = {text = "Works while driving"},
  rebuild = {text = "Rebuilds the car on the spot"}
}

local hovered = {} -- the icon under the mouse this frame: info, title and its corners
local shown = {}   -- the icon the card belongs to
local opacity, waited = 0, 0
local heights = setmetatable({}, {__mode = "k"}) -- info -> height of its card, known after the first frame

-- Reused, so that nothing is created per frame.
local size, position, cornerA = im.ImVec2(0, 0), im.ImVec2(0, 0), im.ImVec2(0, 0)
local paddingX, paddingY = 14, 12
local padding = im.ImVec2(0, 0)

local function drawIcon(x, y, radius, isLit)
  local drawList = im.GetWindowDrawList()
  local mark = isLit and "text" or "muted"
  shapes.circle(drawList, x, y, radius, isLit and "controlActive" or "control")
  local scale = theme.scale()
  shapes.circle(drawList, x, y - radius * 0.46, 1.3 * scale, mark)
  shapes.rect(drawList, x - scale, y - radius * 0.14, x + scale, y + radius * 0.58, mark, 0)
end

-- Draws an icon behind the item before it, on the same line. title replaces the info's own.
function M.icon(info, title)
  if not info then return end
  local itemTop, itemHeight = im.GetItemRectMin().y, im.GetItemRectSize().y
  im.SameLine(0, 6 * theme.scale())
  local corner = im.GetCursorScreenPos()
  local radius = math.floor(im.GetFontSize() * 0.45)
  im.SetCursorPosY(im.GetCursorPosY() + itemTop - corner.y) -- level with the item, also in a table row
  size.x, size.y = radius * 2, itemHeight
  im.Dummy(size)

  title = title or info.title
  local x, y = math.floor(corner.x + radius), math.floor(itemTop + itemHeight / 2)
  local isHovered = im.IsItemHovered() -- false while a slider is dragged or a list is open
  drawIcon(x, y, radius, isHovered)
  if isHovered then
    hovered.info, hovered.title = info, title
    hovered.left, hovered.top, hovered.right, hovered.bottom = x - radius, y - radius, x + radius, y + radius
  end
end

local filled, filledRevision = {}, nil -- text -> the same with its values in the units on show

local function fillIn(text)
  local revision = simpleTune_units.revision()
  if revision ~= filledRevision then filled, filledRevision = {}, revision end
  filled[text] = filled[text] or simpleTune_units.fillIn(text)
  return filled[text]
end

local function coloredText(text, color)
  im.PushStyleColor2(im.Col_Text, theme.colors[color])
  im.TextUnformatted(text)
  im.PopStyleColor()
end

-- The colors here go through GetColorU322, which fades them along with the card.
local function drawTag(tag)
  local corner, height, scale = im.GetCursorScreenPos(), im.GetTextLineHeight(), theme.scale()
  cornerA.x, cornerA.y = corner.x + 4 * scale, corner.y + height / 2
  im.ImDrawList_AddCircleFilled(im.GetWindowDrawList(), cornerA, 3 * scale, im.GetColorU322(theme.colors.muted))
  im.SetCursorPosX(im.GetCursorPosX() + 13 * scale)
  im.TextUnformatted(tag.text)
end

local function drawText(info, title)
  im.PushTextWrapPos(0) -- wrap at the card's edge
  theme.pushBoldFont()
  im.TextUnformatted(title or "")
  theme.popBoldFont()
  local tag = tags[info.tag]
  if tag then drawTag(tag) end
  im.Spacing()
  coloredText(fillIn(info.text), "muted")
  if info.points then
    im.Spacing()
    for _, point in ipairs(info.points) do
      im.TextUnformatted(point[1])
      im.SameLine()
      coloredText(fillIn(point[2]), "muted") -- wraps under its own first letter
    end
  end
  if info.note then
    im.Spacing()
    coloredText(fillIn(info.note), "muted")
  end
  im.PopTextWrapPos()
end

-- Finds the place: right of the icon, else below or above it so that the setting it
-- explains stays in view, else left of it.
local function place(width, height)
  local corner, windowSize = im.GetWindowPos(), im.GetWindowSize()
  local scale = theme.scale()
  local edge, gap = baseEdge * scale, baseGap * scale
  local left, top = corner.x + edge, corner.y + edge
  local right, bottom = corner.x + windowSize.x - edge, corner.y + windowSize.y - edge
  local x, y = shown.right + gap, shown.top - gap
  if x + width > right then
    x = shown.right - width / 2
    if shown.bottom + gap + height <= bottom then
      y = shown.bottom + gap
    elseif shown.top - gap - height >= top then
      y = shown.top - gap - height
    else
      x = shown.left - gap - width
    end
  end
  x = math.max(math.min(x, right - width), left)
  y = math.max(math.min(y, bottom - height), top)
  return x, y
end

local function drawCard()
  local eased = opacity * opacity * (3 - 2 * opacity)
  local info, scale = shown.info, theme.scale()
  local width = cardWidth * scale
  local x, y = place(width, heights[info] or firstHeight * scale)
  position.x, position.y = math.floor(x), math.floor(y + (1 - eased) * slide * scale)
  size.x, size.y = width, 0 -- as high as the text needs
  im.SetNextWindowPos(position, im.Cond_Always)
  im.SetNextWindowSize(size, im.Cond_Always)
  im.PushStyleVar1(im.StyleVar_Alpha, math.max(eased, 0.02))
  im.PushStyleVar1(im.StyleVar_PopupBorderSize, 1)
  padding.x, padding.y = paddingX * scale, paddingY * scale
  im.PushStyleVar2(im.StyleVar_WindowPadding, padding)
  im.PushStyleColor2(im.Col_PopupBg, theme.colors.panel)
  if im.BeginTooltip() ~= false then
    drawText(info, shown.title)
    heights[info] = im.GetWindowHeight()
    im.EndTooltip()
  end
  im.PopStyleColor()
  im.PopStyleVar(3)
end

local function follow()
  shown.info, shown.title = hovered.info, hovered.title
  shown.left, shown.top, shown.right, shown.bottom = hovered.left, hovered.top, hovered.right, hovered.bottom
end

-- Call once per frame inside the SimpleTune window, after everything else is drawn.
function M.draw()
  local dt = im.GetIO().DeltaTime
  local isSame = hovered.info == shown.info and hovered.title == shown.title
  if hovered.info and (isSame or opacity <= 0) then
    if not isSame then waited = 0 end
    follow() -- the icon moves when the tab is scrolled
    waited = waited + dt
    if waited >= openDelay then opacity = math.min(opacity + dt / fadeInTime, 1) end
  else
    waited = 0 -- nothing hovered, or another icon: the old card leaves first
    opacity = math.max(opacity - dt / fadeOutTime, 0)
  end
  hovered.info = nil
  if opacity > 0 and shown.info then drawCard() end
end

return M
