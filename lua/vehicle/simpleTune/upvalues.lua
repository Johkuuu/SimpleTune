-- SimpleTune (vehicle side): read-only access to local variables of game modules.
-- Some values, like the automatic gearbox's shift points, have no official way
-- to reach them. Callers must cope with nil, as a game update can rename them.

local M = {}

function M.find(func, name)
  if type(func) ~= "function" then return nil end
  for i = 1, 200 do
    local upvalueName, value = debug.getupvalue(func, i)
    if not upvalueName then return nil end
    if upvalueName == name then return value end
  end
end

return M
