-- SimpleTune (vehicle side): how light each node of the body may get.
-- Responsibility: work it out from the springs and dampers attached to the node. Nothing is
-- changed here.
--
-- The physics blow up if a node is too light for what is attached to it, and the game's cars
-- are built close to that limit. So only the nodes that are heavy for their springs may lose
-- weight, and only until they are like an ordinary node of this car.
--
-- What counts is how hard a node is held in the direction it is held hardest. Springs around
-- a node share the work, so many of them can be gentler than two that pull the same way: a
-- sliding door on two beams side by side blew up although its springs were few and soft.
--
-- That rule alone was not enough for 4 of the game's 64 cars and trailers. Nodes that get lighter
-- together also shake each other, so no node ever loses more than half of its weight.

local M = {}

local usualShare = 0.5 -- half of the nodes are held less hard for their weight
local lightestShare = 0.5
local maxStiffness = 1e12 -- N/m
local boundedBeam = 2     -- the game's number for a beam with bump stops

local springKeys = {"beamSpring", "springExpansion"}
local dampKeys = {"beamDamp", "beamDampRebound", "beamDampFast", "beamDampReboundFast", "dampExpansion"}
-- The bump stops push on top of the beam itself.
local limitSpringKeys = {"beamLimitSpring"}
local limitDampKeys = {"beamLimitDamp", "beamLimitDampRebound"}

-- Rigid links have no real stiffness value. Their nodes can't lose any weight.
local function getLargest(beam, keys)
  local largest = 0
  for i = 1, #keys do
    local value = tonumber(beam[keys[i]]) or 0
    if value ~= value or value > maxStiffness then return math.huge end
    if value > largest then largest = value end
  end
  return largest
end

-- The springs around a node add up to a symmetric 3x3 matrix, kept as xx, yy, zz, xy, xz, yz.
local function addTo(sums, id, stiffness, x, y, z)
  local sum = sums[id]
  if not sum then
    sum = {0, 0, 0, 0, 0, 0}
    sums[id] = sum
  end
  sum[1], sum[2], sum[3] = sum[1] + stiffness * x * x, sum[2] + stiffness * y * y, sum[3] + stiffness * z * z
  sum[4], sum[5], sum[6] = sum[4] + stiffness * x * y, sum[5] + stiffness * x * z, sum[6] + stiffness * y * z
end

-- The stiffness in the hardest direction: the largest eigenvalue of the matrix.
local function getHardest(sum)
  if not sum then return 0 end
  local xx, yy, zz, xy, xz, yz = sum[1], sum[2], sum[3], sum[4], sum[5], sum[6]
  local mean = (xx + yy + zz) / 3
  if mean ~= mean or mean >= maxStiffness then return math.huge end
  xx, yy, zz = xx - mean, yy - mean, zz - mean
  local size = math.sqrt((xx * xx + yy * yy + zz * zz + 2 * (xy * xy + xz * xz + yz * yz)) / 6)
  if size <= mean * 1e-9 then return mean end -- the same in every direction
  local determinant = xx * (yy * zz - yz * yz) - xy * (xy * zz - yz * xz) + xz * (xy * yz - yy * xz)
  local angle = math.acos(math.min(math.max(determinant / (2 * size * size * size), -1), 1)) / 3
  return mean + 2 * size * math.cos(angle)
end

-- Returns two tables, node ID -> N/m and node ID -> N s/m, in the hardest direction of the node.
local function readLoads(nodes)
  local springs, damps, isBody = {}, {}, {}
  for _, node in ipairs(nodes) do isBody[node.id] = true end
  for _, beam in pairs(v.data.beams or {}) do
    local first, second = v.data.nodes[beam.id1], v.data.nodes[beam.id2]
    if first and second and (isBody[beam.id1] or isBody[beam.id2]) then
      local spring, damp = getLargest(beam, springKeys), getLargest(beam, dampKeys)
      if beam.beamType == boundedBeam then
        spring, damp = spring + getLargest(beam, limitSpringKeys), damp + getLargest(beam, limitDampKeys)
      end
      local x, y, z = first.pos.x - second.pos.x, first.pos.y - second.pos.y, first.pos.z - second.pos.z
      local length = math.sqrt(x * x + y * y + z * z)
      if spring == math.huge or damp == math.huge or length < 1e-6 then
        x, y, z, length = 1, 1, 1, 1 -- no direction: it counts in all of them
      end
      x, y, z = x / length, y / length, z / length
      addTo(springs, beam.id1, spring, x, y, z)
      addTo(springs, beam.id2, spring, x, y, z)
      addTo(damps, beam.id1, damp, x, y, z)
      addTo(damps, beam.id2, damp, x, y, z)
    end
  end
  for id, sum in pairs(springs) do springs[id] = getHardest(sum) end
  for id, sum in pairs(damps) do damps[id] = getHardest(sum) end
  return springs, damps
end

-- Returns the value that "share" of the loads per kilogram lie below.
local function getUsual(nodes, loads, share)
  local rates = {}
  for _, node in ipairs(nodes) do
    local load = loads[node.id] or 0
    if load < math.huge then table.insert(rates, load / node.mass) end
  end
  table.sort(rates)
  return rates[math.max(1, math.ceil(#rates * share))] or 0
end

-- nodes: a list of {id, mass}. Sets the minMass of each, in kg.
function M.setMinMasses(nodes)
  local springs, damps = readLoads(nodes)
  local usualSpring, usualDamp = getUsual(nodes, springs, usualShare), getUsual(nodes, damps, usualShare)
  for _, node in ipairs(nodes) do
    local forSpring = usualSpring > 0 and (springs[node.id] or 0) / usualSpring or node.mass
    local forDamp = usualDamp > 0 and (damps[node.id] or 0) / usualDamp or node.mass
    node.minMass = math.min(math.max(forSpring, forDamp, node.mass * lightestShare), node.mass)
  end
end

return M
