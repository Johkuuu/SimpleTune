-- SimpleTune: keeps every page where the player scrolled to while the car is rebuilt.
-- A rebuild leaves the page with a single line for a moment, and ImGui moves the scroll
-- position to the top of a page that short. So the page keeps its height until it is back,
-- also one that is opened in that moment. Another car starts the pages about the car at the top.

local M = {}

local im = ui_imgui
local widgets = require("simpleTune/ui/widgets")

local waitSeconds = 10 -- a rebuild that takes longer has failed, or the player left the car
-- A page that is still shorter this long after a rebuild, or after it was opened again, really is
-- shorter. The first live values also take a moment to come.
local holdSeconds = 0.5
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

-- Call inside the page's scrolling area, after the page was drawn. tab: see tabRegistry.lua.
function M.afterPage(tab)
  local state = simpleTune_bridge.getState() -- asked again, as the page may have started a rebuild
  local page, frame = pages[tab.id], im.GetFrameCount()
  if not page then
    page = {height = 0, holdLeft = 0, frame = frame}
    pages[tab.id] = page
  end
  local wasAway = frame - page.frame > 1
  page.frame = frame
  if isOtherCar(page, state) then
    page.vehicleId, page.vehicleName, page.height = state.vehicleId, state.info and state.info.vehicleName, 0
    if not tab.isForAllCars then im.SetScrollY(0) end
  elseif wasAway then
    page.holdLeft = state.info and holdSeconds or waitSeconds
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
