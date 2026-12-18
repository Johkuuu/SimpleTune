-- SimpleTune (vehicle side): read-only access to local variables of game modules.
-- Some values, like the automatic gearbox's shift points, have no official way
-- to reach them. Callers must cope with nil, as a game update can rename them.

local M = {}

local function search(func, name)
  for i = 1, 200 do
    local upvalueName, value = debug.getupvalue(func, i)
    if not upvalueName then return nil end
    if upvalueName == name then return value end
  end
end

-- Nil if the variable is not there, or if the game no longer allows looking.
function M.find(func, name)
  if type(func) ~= "function" then return nil end
  local ok, value = pcall(search, func, name)
  if ok then return value end
  return nil
end

return M
