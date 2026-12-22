-- SimpleTune: is one of the game's own menus open?
-- Responsibility: ask the game without ever raising an error, as this runs every frame.

local M = {}

local hasFailed = false -- so that a problem is logged once

local function read()
  return core_input_bindings.getMenuActionMapEnabled() == true
end

-- False if the game can't tell, so that SimpleTune stays usable.
function M.isOpen()
  local ok, isOpen = pcall(read)
  if ok then return isOpen end
  if not hasFailed then
    hasFailed = true
    log("W", "simpleTune", "Can't tell if a game menu is open: " .. tostring(isOpen))
  end
  return false
end

return M
