-- SimpleTune (vehicle side): read-only access to local variables of game modules.
-- Some values, like the automatic gearbox's shift points, have no official way
-- to reach them. Callers must cope with nil, as a game update can rename them. Each name
-- that can't be found is logged once.

local M = {}

local logTag = "simpleTune"
local warned = {} -- names already logged

local function warn(name, reason)
  if warned[name] then return end
  warned[name] = true
  log("W", logTag, string.format("Could not read the game's variable %s: %s", name, reason))
end

-- Returns the value and true if the variable is there. Its value can be nil.
local function search(func, name)
  for i = 1, 200 do
    local upvalueName, value = debug.getupvalue(func, i)
    if not upvalueName then return nil end
    if upvalueName == name then return value, true end
  end
end

-- Nil if the variable is not there, or if the game no longer allows looking.
function M.find(func, name)
  if type(func) ~= "function" then
    warn(name, "the function that uses it is missing")
    return nil
  end
  local ok, value, isFound = pcall(search, func, name)
  if ok and isFound then return value end
  warn(name, ok and "it is not there, a game update may have renamed it" or tostring(value))
  return nil
end

return M
