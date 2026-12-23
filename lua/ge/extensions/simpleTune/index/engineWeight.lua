-- SimpleTune: works out what an engine weighs from its part data. No file access here.
-- The game gives a car its weight through its nodes, and an engine part brings the nodes of
-- its block and accessories. What sits in parts of its own (intake, turbo, exhaust, gearbox)
-- is not counted: on a swap the car keeps its own.

local M = {}

-- A weight can be a tuning variable of the part ("$weight"). Its default value then counts.
local function readDefaults(part)
  local defaults = {}
  for _, row in ipairs(type(part.variables) == "table" and part.variables or {}) do
    if type(row) == "table" and type(row[1]) == "string" then defaults[row[1]] = row[5] end
  end
  return defaults
end

-- part: a part as it is in its file. In its list of nodes, a row of settings counts for every
-- node after it, and settings at the end of a node's row for that node alone.
-- Returns kg, or nil if the part has no nodes or the weight of one of them is not known.
function M.read(part)
  if type(part.nodes) ~= "table" then return nil end
  local defaults, weights = readDefaults(part), {}
  local weight, scale -- the settings that count from here on

  local function getSettings(row)
    local newWeight, newScale = row.nodeWeight, row.scalenodeWeight
    if newWeight == nil then newWeight = weight end
    if newScale == nil then newScale = scale end
    return newWeight, newScale
  end

  for i = 2, #part.nodes do -- the first row is the header
    local row = part.nodes[i]
    if type(row) == "table" and row[1] == nil then
      weight, scale = getSettings(row)
    elseif type(row) == "table" then
      local options = row[#row]
      local nodeWeight, nodeScale = weight, scale
      if type(options) == "table" then nodeWeight, nodeScale = getSettings(options) end
      -- By name, as a node that is listed twice exists once.
      weights[tostring(row[1])] = (tonumber(defaults[nodeWeight] or nodeWeight) or 0 / 0) * (tonumber(nodeScale) or 1)
    end
  end

  local sum = 0
  for _, nodeWeight in pairs(weights) do sum = sum + nodeWeight end
  return sum > 0 and sum < math.huge and sum or nil -- "not a number" is not above 0 either
end

return M
