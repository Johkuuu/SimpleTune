-- SimpleTune: keeps the window above what the game itself draws on the screen.
-- Responsibility: notice when one of the game's own ImGui overlays (the minimap, the
-- performance display) appears, and put the SimpleTune window back in front of it.
--
-- The game's gauges and messages are HTML and always lie under ImGui windows. The
-- overlays are ImGui windows themselves, and ImGui puts a window that appears in front
-- of all others: the minimap does so each time the player comes back from a menu.

local M = {}

local im = ui_imgui

local lastMinimapFrame -- the ImGui frame the minimap was last drawn in
local wasMetricsShown = false
local isWaiting = false -- an overlay may still be drawn after us in this frame

-- The minimap draws itself now. Returns true when it was not there in the last frame.
function M.minimapDrawn()
  local frame = im.GetFrameCount()
  local hasAppeared = lastMinimapFrame == nil or frame - lastMinimapFrame > 1
  lastMinimapFrame = frame
  return hasAppeared
end

local function isMetricsShown()
  return core_metrics ~= nil and (core_metrics.currentMode or 0) ~= 0
end

-- Call every frame before the window begins. Returns true when the window has to come to
-- the front: in the frame the performance display appears, and in the one after it.
function M.hasNewOverlay()
  local isShown = isMetricsShown()
  local hasAppeared = isShown and not wasMetricsShown
  local needsRaise = hasAppeared or isWaiting
  wasMetricsShown, isWaiting = isShown, hasAppeared
  return needsRaise
end

function M.raise(windowName)
  im.SetWindowFocus2(windowName)
end

return M
