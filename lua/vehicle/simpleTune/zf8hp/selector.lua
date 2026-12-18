-- SimpleTune (vehicle side): the 8HP's selector positions.
-- Responsibility: the list P, R, N, D, S, M1..M8 and which one is chosen. The shift
-- logic decides what each position does; this module only keeps track of it.

local M = {}

local modes = {}      -- index -> name
local indexOf = {}    -- name -> index
local current = "N"

function M.init(maxGear, defaultMode)
  modes, indexOf = {}, {}
  for _, name in ipairs({"P", "R", "N", "D", "S"}) do table.insert(modes, name) end
  for gear = 1, maxGear do table.insert(modes, "M" .. gear) end
  for i, name in ipairs(modes) do indexOf[name] = i end
  current = indexOf[defaultMode] and defaultMode or "P"
end

function M.get() return current end

-- "P", "R", "N", "D", "S" or "M".
function M.letter() return current:sub(1, 1) end

-- The gear of an M position, nil otherwise.
function M.manualGear() return current:sub(1, 1) == "M" and tonumber(current:sub(2)) or nil end

function M.isForward()
  local letter = current:sub(1, 1)
  return letter == "D" or letter == "S" or letter == "M"
end

function M.exists(name) return indexOf[name] ~= nil end

function M.set(name)
  if indexOf[name] then current = name end
end

-- The position one step up (+1) or down (-1) the list.
function M.neighbour(direction)
  local index = math.min(math.max(indexOf[current] + direction, 1), #modes)
  return modes[index]
end

-- What the dashboard shows: "D", or "S3" / "M3" with the gear.
function M.gearName(gearIndex)
  local letter = current:sub(1, 1)
  if letter == "S" or letter == "M" then return letter .. tostring(gearIndex) end
  return current
end

-- Position of the lever between 0 and 1, and its index.
function M.position()
  local index = indexOf[current] or 1
  return (index - 1) / math.max(#modes - 1, 1), index
end

return M
