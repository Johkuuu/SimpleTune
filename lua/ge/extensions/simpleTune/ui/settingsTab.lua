-- SimpleTune: Settings tab. Settings of the mod itself, not of the car.

local M = {}

local im = ui_imgui
local texts = require("simpleTune/ui/infoTexts").settings
local segments = require("simpleTune/ui/segments")
local shapes = require("simpleTune/ui/shapes")
local theme = require("simpleTune/ui/theme")
local widgets = require("simpleTune/ui/widgets")

M.id = "settings"
M.title = "Settings"
M.order = 90
M.isForAllCars = true -- (see tabRegistry.lua)

local labelWidth = 150 -- the choices start here, so that they line up
local gameMark = "Game"
local size = im.ImVec2(0, 0) -- reused, so that nothing is created per frame

-- A small mark under the unit the game's own options use. Leaves room for it below the row.
local function drawGameMark(kind, left, top)
  local x = left
  for _, option in ipairs(kind.options) do
    local width = segments.width(option.label)
    if option.id == kind.gameUnit.id then
      x = x + (width - im.CalcTextSize(gameMark).x) / 2
      break
    end
    x = x + width
  end
  local height = im.GetTextLineHeight()
  shapes.text(im.GetWindowDrawList(), x, top + im.GetFrameHeight() + 1, "muted", gameMark)
  size.x, size.y = 1, height
  im.Dummy(size)
end

local function drawUnits()
  widgets.section("UNITS", texts.units)
  local units, choiceX = simpleTune_units, labelWidth * theme.scale()
  for _, kind in ipairs(units.getKinds()) do
    im.AlignTextToFramePadding()
    im.TextUnformatted(kind.title)
    im.SameLine(choiceX)
    local position = im.GetCursorScreenPos()
    local left, top = position.x, position.y
    local picked = widgets.choice(kind.options, kind.choice)
    drawGameMark(kind, left, top)
    if picked and picked ~= kind.choice then units.setChoice(kind.id, picked) end
  end
  im.Spacing()
  if widgets.button("Use game units", not units.isAllGame()) then
    for _, kind in ipairs(units.getKinds()) do units.setChoice(kind.id, units.gameChoice) end
  end
  widgets.info(texts.followGame)
end

function M.draw()
  drawUnits()
end

return M
