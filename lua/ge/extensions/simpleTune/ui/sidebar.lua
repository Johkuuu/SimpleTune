-- SimpleTune: the menu on the left side of the window.
-- Responsibility: the title, one entry per category and the rev gauge.

local M = {}

local im = ui_imgui
local shapes = require("simpleTune/ui/shapes")
local theme = require("simpleTune/ui/theme")

local width, entryHeight, gaugeRadius = 172, 30, 40
local redlineShare = 0.9 -- the gauge turns pink above this share of the highest revs
local size = im.ImVec2(0, 0) -- reused, so that nothing is created per frame
local entryIds = {} -- tab id -> ImGui id
local rpmText, shownRPM

local function drawTitle(scale)
  local position, drawList = im.GetCursorScreenPos(), im.GetWindowDrawList()
  local radius = 13 * scale
  shapes.circle(drawList, position.x + radius, position.y + radius, radius, "pink")
  theme.pushBoldFont()
  shapes.text(drawList, position.x + radius - im.CalcTextSize("S").x / 2, position.y + radius - im.GetTextLineHeight() / 2, "text", "S")
  shapes.text(drawList, position.x + radius * 2 + 9 * scale, position.y + radius - im.GetTextLineHeight() / 2, "text", "SimpleTune")
  im.PopFont()
  size.x, size.y = 1, radius * 2 + 8 * scale
  im.Dummy(size)
end

-- Returns true when the player clicks the entry.
local function drawEntry(tab, isActive, scale)
  entryIds[tab.id] = entryIds[tab.id] or "##simpleTuneEntry" .. tab.id
  local position = im.GetCursorScreenPos()
  size.x, size.y = im.GetContentRegionAvailWidth(), entryHeight * scale
  local clicked = im.InvisibleButton(entryIds[tab.id], size)
  local drawList, right, bottom = im.GetWindowDrawList(), position.x + size.x, position.y + size.y
  if isActive then
    shapes.rect(drawList, position.x, position.y, right, bottom, "control", 6)
    shapes.rect(drawList, position.x, position.y + 6 * scale, position.x + 3 * scale, bottom - 6 * scale, "pink", 2)
  elseif im.IsItemHovered() then
    shapes.rect(drawList, position.x, position.y, right, bottom, "purpleFaint", 6)
  end
  local textY = position.y + (size.y - im.GetTextLineHeight()) / 2
  shapes.text(drawList, position.x + 14 * scale, textY, isActive and "text" or "muted", tab.title)
  return clicked
end

-- The number is rounded so that the text only changes a few times per second.
local function drawGauge(rpm, maxRPM, scale)
  local radius = gaugeRadius * scale
  local needed = radius * 2 + 22 * scale
  local free = im.GetContentRegionAvail().y
  if free < needed then return end -- a low window has no room for it
  size.x, size.y = 1, free - needed
  im.Dummy(size)

  local position, drawList = im.GetCursorScreenPos(), im.GetWindowDrawList()
  local x, y = position.x + im.GetContentRegionAvailWidth() / 2, position.y + radius + 4 * scale
  local fraction = maxRPM > 0 and math.min(math.max(rpm / maxRPM, 0), 1) or 0
  shapes.gauge(x, y, radius, 6 * scale, fraction, fraction > redlineShare and "pink" or "purple")

  local rounded = math.floor(rpm / 50 + 0.5) * 50
  if rounded ~= shownRPM then shownRPM, rpmText = rounded, string.format("%d", rounded) end
  theme.pushBoldFont()
  shapes.text(drawList, x - im.CalcTextSize(rpmText).x / 2, y - im.GetTextLineHeight() / 2 - 2 * scale, "text", rpmText)
  im.PopFont()
  shapes.text(drawList, x - im.CalcTextSize("RPM").x / 2, y + radius * 0.55, "muted", "RPM")
end

-- tabs: the categories to list, each {id, title}. Returns the id of the one the player clicked, if any.
function M.draw(tabs, activeId, state)
  local scale, clickedId = theme.scale(), nil
  size.x, size.y = width * scale, 0
  if im.BeginChild1("simpleTuneSidebar", size, true, im.WindowFlags_NoScrollbar) then
    drawTitle(scale)
    for _, tab in ipairs(tabs) do
      if drawEntry(tab, tab.id == activeId, scale) then clickedId = tab.id end
    end
    local info = state.info
    if info and info.hasEngine then
      drawGauge(state.live and state.live.rpm or 0, state.result and state.result.maxRPM or info.maxRPM or 0, scale)
    end
  end
  im.EndChild()
  return clickedId
end

return M
