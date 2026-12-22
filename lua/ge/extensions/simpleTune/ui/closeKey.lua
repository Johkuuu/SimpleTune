-- SimpleTune: the key that closes the window (Esc unless the player binds another).
-- Responsibility: let the close action listen only while the window is on show, so that
-- Esc closes the window first and opens the game's menu as always once it is closed.
--
-- The action has an action map of its own (see core/input/actions/simple_tune.json).
-- Pushed first, that map gets a key before the game's own maps do; popped, it gets none.
-- Only keys bound to the close action are taken: a gamepad's menu button still opens the menu.

local M = {}

local mapName = "SimpleTuneActionMap"
local isListening -- nil until first set: a map pushed before a Lua reload is still pushed

function M.setListening(wanted)
  if wanted == isListening then return end
  local map = scenetree.findObject(mapName)
  if not map then return end -- the game has not read the bindings yet
  if wanted then map:pushFirst() else map:pop() end
  isListening = wanted
end

return M
