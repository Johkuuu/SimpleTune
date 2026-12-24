-- SimpleTune (vehicle side): the nodes that make up the body, and where the axles are.
-- Responsibility: read them from the vehicle's data. Nothing is changed here.
-- Wheels, tires and hubs are not part of the body.

local M = {}

local driveline = require("simpleTune/driveline")

local managedTolerance = 0.01

-- Returns a list of {id, mass, y}. y is the position along the car, in meters.
function M.readNodes()
  local nodes = {}
  for _, node in pairs(v.data.nodes or {}) do
    local mass = tonumber(node.nodeWeight)
    if mass and mass > 0 and not node.wheelID and node.pos then
      table.insert(nodes, {id = node.cid, mass = mass, y = node.pos.y})
    end
  end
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

-- Returns the mass of all wheel nodes, in kg.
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
