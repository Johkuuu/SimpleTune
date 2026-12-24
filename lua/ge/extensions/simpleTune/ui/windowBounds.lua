-- SimpleTune: keeps the window on the game screen.
-- Responsibility: stop the window where the screen ends while it is dragged, bring it
-- back when the screen gets smaller, and never let it grow larger than the screen.
--
-- ImGui moves a dragged window to the mouse before the window is drawn. To stop it at
-- the edge in that same frame, this file works out where the mouse will put the window
-- (the mouse position plus the distance at which the title bar was grabbed) and sets
-- the limited position before the window begins.

local M = {}

local im = ui_imgui

local x, y, width, height -- where the window was in the last frame, nil before the first one
local grabX, grabY = 0, 0 -- from the mouse to the window's corner
local wasDown, isMoving, isResizing = false, false, false
local position, pivot = im.ImVec2(0, 0), im.ImVec2(0, 0) -- reused, so that nothing is created per frame

-- A window that is larger than the screen keeps its title bar in view.
local function limit(value, lowest, highest)
  return math.max(math.min(value, highest), lowest)
end

-- Call before the window begins. minSize and maxSize are the limits for resizing;
-- maxSize is set to the size of the screen.
function M.beforeBegin(minSize, maxSize)
  local viewport = im.GetMainViewport()
  local left, top = viewport.Pos.x, viewport.Pos.y
  local screenWidth, screenHeight = viewport.Size.x, viewport.Size.y
  maxSize.x, maxSize.y = math.max(screenWidth, minSize.x), math.max(screenHeight, minSize.y)
  im.SetNextWindowSizeConstraints(minSize, maxSize)
  im.SetNextWindowViewport(viewport.ID) -- never becomes a window of its own outside the game
  -- ImGui works out the new size from the window's corner. Moving that while a side is dragged
  -- past the end of the screen would make the window grow on every frame, so it waits.
  if not x or isResizing then return end

  local wantedX, wantedY = x, y
  if isMoving and im.IsMouseDown(0) then
    local mouse = im.GetMousePos()
    wantedX, wantedY = mouse.x + grabX, mouse.y + grabY
  end
  local insideX = limit(wantedX, left, left + screenWidth - width)
  local insideY = limit(wantedY, top, top + screenHeight - height)
  if insideX == wantedX and insideY == wantedY then return end
  position.x, position.y = insideX, insideY
  im.SetNextWindowPos(position, im.Cond_Always, pivot)
end

-- Notices a drag: the mouse is held and the window follows it at a fixed distance.
local function watchDrag(cornerX, cornerY)
  local isDown = im.IsMouseDown(0)
  if not isDown then
    isMoving = false
  elseif not isMoving then
    local mouse = im.GetMousePos()
    local offsetX, offsetY = cornerX - mouse.x, cornerY - mouse.y
    local hasMoved = cornerX ~= x or cornerY ~= y
    local follows = math.abs(offsetX - grabX) < 1 and math.abs(offsetY - grabY) < 1
    if wasDown and hasMoved and follows then
      isMoving = true -- the distance is kept as it is until the mouse is released
    else
      grabX, grabY = offsetX, offsetY
    end
  end
  wasDown = isDown
end

-- Call inside the window, every frame it is drawn.
function M.remember()
  local corner, size = im.GetWindowPos(), im.GetWindowSize()
  local hasNewSize = x ~= nil and (size.x ~= width or size.y ~= height)
  isResizing = im.IsMouseDown(0) and (isResizing or wasDown and hasNewSize and not isMoving)
  watchDrag(corner.x, corner.y)
  x, y, width, height = corner.x, corner.y, size.x, size.y
end

return M
