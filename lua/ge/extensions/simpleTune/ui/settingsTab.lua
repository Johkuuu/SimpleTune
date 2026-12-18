-- SimpleTune: Settings tab. Settings of the mod itself, not of the car.

local M = {}

local im = ui_imgui
local texts = require("simpleTune/ui/infoTexts").settings
local theme = require("simpleTune/ui/theme")
local widgets = require("simpleTune/ui/widgets")

M.id = "settings"
M.title = "Settings"
M.order = 90

local labelWidth = 150 -- the choices start here, so that they line up

local function drawUnits()
  widgets.section("UNITS", texts.units)
  local units, choiceX = simpleTune_units, labelWidth * theme.scale()
  for _, kind in ipairs(units.getKinds()) do
    im.AlignTextToFramePadding()
    im.TextUnformatted(kind.title)
    im.SameLine(choiceX)
    local picked = widgets.choice(kind.options, kind.choice)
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
