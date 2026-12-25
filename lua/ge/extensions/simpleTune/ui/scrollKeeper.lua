-- SimpleTune: keeps every page where the player scrolled to while the car is rebuilt.
-- A rebuild leaves the page with a single line for a moment, and ImGui moves the scroll
-- position to the top of a page that short. So the page keeps its height until it is back,
-- also one that is opened in that moment. Another car starts every page at the top.

local M = {}

local im = ui_imgui
local widgets = require("simpleTune/ui/widgets")

local waitSeconds = 10 -- a rebuild that takes longer has failed, or the player left the car
local holdSeconds = 0.5 -- a page that is still shorter this long after a rebuild really is shorter
local emptySize = im.ImVec2(0, 0)

-- page id -> {vehicleId, vehicleName = the car it was drawn for, height = when it was last
-- drawn in full, holdLeft = seconds, frame = when it was last on show}
local pages = {}

-- A rebuild takes the car away for a moment and brings it back with the same ID. A car that
-- is picked in its place gets that ID too, but has another name.
local function isOtherCar(page, state)
  if state.vehicleId ~= nil and state.vehicleId ~= page.vehicleId then return true end
  return state.info ~= nil and state.info.vehicleName ~= page.vehicleName
end

-- Call inside the page's scrolling area, after the page was drawn.
function M.afterPage(id)
  local state = simpleTune_bridge.getState() -- asked again, as the page may have started a rebuild
  local page, frame = pages[id], im.GetFrameCount()
  if not page then
    page = {height = 0, holdLeft = 0, frame = frame}
    pages[id] = page
  end
  local wasAway = frame - page.frame > 1
  page.frame = frame
  if isOtherCar(page, state) then
    page.vehicleId, page.vehicleName, page.height = state.vehicleId, state.info and state.info.vehicleName, 0
    im.SetScrollY(0)
  elseif wasAway and state.info then
    page.height = 0 -- it can have become shorter since, and that is no rebuild
  end
  local bottom = im.GetCursorPosY()
  if bottom >= page.height then
    page.height, page.holdLeft = bottom, waitSeconds
    return
  end
  if state.info then page.holdLeft = math.min(page.holdLeft, holdSeconds) end
  page.holdLeft = page.holdLeft - im.GetIO().DeltaTime
  if page.holdLeft <= 0 then
    page.height = bottom
    return
  end
  local top = im.GetScrollY()
  if not state.info and bottom < top then -- the page's own line is out of view
    im.SetCursorPosY(top + im.GetStyle().WindowPadding.y)
    widgets.mutedText("Waiting for the vehicle...")
  end
  im.SetCursorPosY(page.height)
  im.Dummy(emptySize)
end

return M
