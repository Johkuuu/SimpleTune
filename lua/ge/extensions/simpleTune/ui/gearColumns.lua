-- SimpleTune: places one slider per forward gear in two columns that share the width of the window.

local M = {}

local im = ui_imgui
local theme = require("simpleTune/ui/theme")

local columnGap = 28 -- between the two columns
local narrowestSlider = 90

-- drawSlider(gear, ...) draws the slider of one gear and gets everything after it.
function M.draw(count, drawSlider, ...)
  local secondColumn = math.floor(im.GetContentRegionAvailWidth() / 2)
  im.PushItemWidth(math.max(secondColumn - columnGap * theme.scale(), narrowestSlider * theme.scale()))
  local top
  for gear = 1, count do
    if gear % 2 == 0 then
      im.SetCursorPosX(secondColumn)
      im.SetCursorPosY(top) -- level with the left one
    end
    top = im.GetCursorPosY()
    drawSlider(gear, ...)
  end
  im.PopItemWidth()
end

return M
