-- SimpleTune (vehicle side): the nodes that make up the body, and where the axles are.
-- Responsibility: read them from the vehicle's data. Nothing is changed here.
-- Wheels, tires and hubs are not part of the body.

local M = {}

local driveline = require("simpleTune/driveline")

local usualShare = 0.5 -- half of the nodes have a lower stiffness for their weight
local maxSpring = 1e12 -- N/m
local managedTolerance = 0.01

-- Returns node ID -> the summed stiffness and damping of everything attached to it.
local function readLoads()
  local springs, damps = {}, {}
  for _, beam in pairs(v.data.beams or {}) do
    -- Rigid links have no real stiffness value; their nodes are left alone (see below).
    local spring = math.max(tonumber(beam.beamSpring) or 0, tonumber(beam.beamLimitSpring) or 0)
    local damp = math.max(tonumber(beam.beamDamp) or 0, tonumber(beam.beamLimitDamp) or 0)
    if spring ~= spring or spring > maxSpring then spring = math.huge end
    if damp ~= damp or damp > maxSpring then damp = math.huge end
    for _, id in ipairs({beam.id1, beam.id2}) do
      springs[id], damps[id] = (springs[id] or 0) + spring, (damps[id] or 0) + damp
    end
  end
  return springs, damps
end

-- Returns the value that "share" of the sorted list lies below.
local function getPercentile(values, share)
  table.sort(values)
  return values[math.max(1, math.ceil(#values * share))] or 0
end

-- The physics blow up if a node is too light for the springs attached to it, and the
-- game's cars are built close to that limit. So only the nodes that are heavy for their
-- springs may lose weight, and only until they are like an ordinary node of this car.
local function setMinMasses(nodes)
  local springs, damps = readLoads()
  local springRatios, dampRatios = {}, {}
  for _, node in ipairs(nodes) do
    local spring, damp = springs[node.id] or 0, damps[node.id] or 0
    if spring < math.huge then table.insert(springRatios, spring / node.mass) end
    if damp < math.huge then table.insert(dampRatios, damp / node.mass) end
  end
  local usualSpring, usualDamp = getPercentile(springRatios, usualShare), getPercentile(dampRatios, usualShare)
  for _, node in ipairs(nodes) do
    local forSpring = usualSpring > 0 and (springs[node.id] or 0) / usualSpring or node.mass
    local forDamp = usualDamp > 0 and (damps[node.id] or 0) / usualDamp or node.mass
    node.minMass = math.min(math.max(forSpring, forDamp), node.mass)
  end
end

-- Returns a list of {id, mass, minMass, y}. y is the position along the car, in meters.
function M.readNodes()
  local nodes = {}
  for _, node in pairs(v.data.nodes or {}) do
    local mass = tonumber(node.nodeWeight)
    if mass and mass > 0 and not node.wheelID and node.pos then
      table.insert(nodes, {id = node.cid, mass = mass, y = node.pos.y})
    end
  end
  setMinMasses(nodes)
  return nodes
end

-- The game itself changes the weight of some nodes shortly after the car appears, for
-- example for the fuel. Returns the nodes it has left alone.
function M.withoutGameManaged(nodes)
  local free = {}
  for _, node in ipairs(nodes) do
    if math.abs(obj:getNodeMass(node.id) - node.mass) < node.mass * managedTolerance then table.insert(free, node) end
  end
  return free
end

-- Returns the mass of all wheel nodes, in kg, in kg.
function M.readWheelMass()
  local mass = 0
  for _, node in pairs(v.data.nodes or {}) do
    if node.wheelID then mass = mass + (tonumber(node.nodeWeight) or 0) end
  end
  return mass
end

-- Returns the average y of the front wheels and of the rear wheels. Nil without such wheels.
function M.readAxles()
  local sums = {front = {y = 0, count = 0}, rear = {y = 0, count = 0}}
  for _, wheel in pairs(v.data.wheels or {}) do
    local node = v.data.nodes[wheel.node1]
    if node then
      local sum = sums[driveline.isFrontWheel(wheel.name) and "front" or "rear"]
      sum.y, sum.count = sum.y + node.pos.y, sum.count + 1
    end
  end
  local front = sums.front.count > 0 and sums.front.y / sums.front.count or nil
  local rear = sums.rear.count > 0 and sums.rear.y / sums.rear.count or nil
  return front, rear
end

-- The whole car's weight right now, in kg.
function M.readTotalMass()
  local mass = 0
  for _, node in pairs(v.data.nodes or {}) do mass = mass + (obj:getNodeMass(node.cid) or 0) end
  return mass
end

return M
