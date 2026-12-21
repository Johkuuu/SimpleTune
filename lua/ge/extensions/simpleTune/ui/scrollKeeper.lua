-- SimpleTune: keeps the page where the player scrolled to while the car is rebuilt.
-- A rebuild leaves the page with a single line for a moment, and ImGui moves the scroll
-- position to the top of a page that short. So the page keeps its height until it is back.

local M = {}

local im = ui_imgui
local widgets = require("simpleTune/ui/widgets")

local waitSeconds = 10 -- a rebuild that takes longer has failed, or the player left the car
local holdSeconds = 0.5 -- a page that is still shorter this long after a rebuild really is shorter
local emptySize = im.ImVec2(0, 0)

local pageId, vehicleId -- what the height belongs to
local height = 0 -- of the page when it was last drawn in full
local holdLeft = 0 -- seconds

-- Call inside the page's scrolling area, after the page was drawn.
function M.afterPage(id)
  local state = simpleTune_bridge.getState() -- asked again, as the page may have started a rebuild
  -- A rebuild takes the car away for a moment and brings it back with the same ID.
  local isOtherCar = state.vehicleId ~= nil and state.vehicleId ~= vehicleId
  if id ~= pageId or isOtherCar then
    pageId, vehicleId, height = id, state.vehicleId, 0
  end
  local bottom = im.GetCursorPosY()
  if bottom >= height then
    height, holdLeft = bottom, waitSeconds
    return
  end
  if state.info then holdLeft = math.min(holdLeft, holdSeconds) end
  holdLeft = holdLeft - im.GetIO().DeltaTime
  if holdLeft <= 0 then
    height = bottom
    return
  end
  local top = im.GetScrollY()
  if not state.info and bottom < top then -- the page's own line is out of view
    im.SetCursorPosY(top + im.GetStyle().WindowPadding.y)
    widgets.mutedText("Waiting for the vehicle...")
  end
  im.SetCursorPosY(height)
  im.Dummy(emptySize)
end

return M
