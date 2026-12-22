-- SimpleTune: keeps the window above what the game itself draws on the screen.
-- Responsibility: notice when one of the game's own ImGui overlays (the minimap, the
-- performance display) comes to the front, and put the SimpleTune window before it again.
--
-- The game's gauges and messages are HTML and always lie under ImGui windows. The
-- overlays are ImGui windows themselves. ImGui puts a window in front of all others
-- - when it gets the focus, which every window does that appears: the minimap does so
--   each time the player comes back from a menu;
-- - when it changes viewport. ImGui shows a window that does not fit in the game's window
--   in a system window (viewport) of its own, and takes it back once it fits again.

local M = {}

local im = ui_imgui

local minimapViewport -- id of the viewport the minimap was last drawn in
local wasMetricsShown = false
local isWaiting = false -- the performance display may still be drawn after us in this frame

-- Call while the minimap draws itself, so that ImGui's current window is the minimap.
-- Returns true when it may have come to the front. It takes no mouse or keyboard input, so
-- it has no use for the focus it gets.
function M.hasMinimapComeToFront()
  local viewport = im.GetWindowViewport().ID
  local hasMoved = viewport ~= minimapViewport
  minimapViewport = viewport
  return hasMoved or im.IsWindowFocused()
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
