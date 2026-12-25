-- SimpleTune (vehicle side): downforce and air resistance.
-- Responsibility: push the body down and hold it back, depending on the speed.
--
-- The game can't change a car's own aerodynamics while driving, so the settings are
-- added on top as forces. They act on the heaviest parts of the body above each axle.

local M = {}

local bodyNodes = require("simpleTune/bodyNodes")

local gravity = 9.81
local airDensity = 1.225      -- kg/m^3 at sea level
local referenceSpeed = 44.44  -- m/s (160 km/h); downforce settings are in kg at this speed
local dragPerDownforce = 0.2  -- a wing holds the car back by a fifth of what it pushes down
local zoneLength = 0.45       -- meters in front of and behind an axle
local nodesPerZone = 8
local minSpeed = 3            -- m/s
local minDragArea, maxDragArea = 0.4, 9 -- m^2, from a small car to a truck

M.limits = {drag = {0, 20}} -- see settingLimits.lua; downforce depends on the car's weight

local zones      -- {front = {node IDs}, rear = {node IDs}}
local dragArea   -- m^2, estimated drag coefficient times frontal area
local current    -- last settings applied
local force, press, up, back = vec3(), vec3(), vec3(), vec3() -- reused, so that nothing is created per frame

local function readZone(nodes, axleY)
  local near = {}
  for _, node in ipairs(nodes) do
    if math.abs(node.y - axleY) < zoneLength then table.insert(near, node) end
  end
  table.sort(near, function(a, b) return a.mass > b.mass end)
  local ids = {}
  for i = 1, math.min(nodesPerZone, #near) do ids[i] = near[i].id end
  return #ids > 0 and ids or nil
end

-- Width times height of the body, times a typical drag coefficient.
local function estimateDragArea()
  local minX, maxX, minZ, maxZ = math.huge, -math.huge, math.huge, -math.huge
  for _, node in pairs(v.data.nodes or {}) do
    local pos = node.pos
    minX, maxX, minZ, maxZ = math.min(minX, pos.x), math.max(maxX, pos.x), math.min(minZ, pos.z), math.max(maxZ, pos.z)
  end
  local area = (maxX - minX) * (maxZ - minZ) * 0.85 * 0.35
  return math.min(math.max(area, minDragArea), maxDragArea)
end

-- Must run before anything is changed.
function M.init()
  local nodes = bodyNodes.readNodes()
  local front, rear = bodyNodes.readAxles()
  zones = {front = front and readZone(nodes, front), rear = rear and readZone(nodes, rear)}
  dragArea = estimateDragArea()
  local mass = bodyNodes.readWheelMass()
  for _, node in ipairs(nodes) do mass = mass + node.mass end
  M.limits.downforce = {0, mass}
  current = nil
end

-- Returns {aero = {front, rear, drag}}: which settings the vehicle has.
function M.getInfo()
  if not zones then return nil end
  local hasZone = zones.front ~= nil or zones.rear ~= nil
  return {aero = {front = zones.front ~= nil, rear = zones.rear ~= nil, drag = hasZone}}
end

-- settings: see simpleTune/bodyTuner.lua on the GE side
function M.apply(settings)
  local hasAero = (settings.downforceFront or 0) > 0 or (settings.downforceRear or 0) > 0 or (settings.drag or 1) ~= 1
  local hasZone = zones ~= nil and (zones.front ~= nil or zones.rear ~= nil) -- nothing to push on without one
  current = hasAero and hasZone and settings or nil
end

-- Pushes every node of a zone down by "downforce" and back by "drag" newtons.
local function pushZone(ids, downforce, drag, dt)
  if not ids then return end
  force:setScaled2(back, drag + downforce * dragPerDownforce)
  press:setScaled2(up, -downforce)
  force:setAdd(press)
  for i = 1, #ids do obj:applyForceVectorTime(ids[i], force, dt) end
end

-- Downforce in newtons for one node of a zone.
local function getDownforce(ids, kilograms, speedFactor)
  return ids and kilograms and kilograms * gravity * speedFactor / #ids or 0
end

function M.update(dt)
  if not current then return end
  local speed = obj:getAirflowSpeed()
  if speed < minSpeed then return end
  local speedFactor = (speed / referenceSpeed) ^ 2
  local front = getDownforce(zones.front, current.downforceFront, speedFactor)
  local rear = getDownforce(zones.rear, current.downforceRear, speedFactor)

  -- The airflow includes the wind, but the direction it comes from is not known. So what holds
  -- the car back goes by its speed over the ground, and a standing car is not pushed around.
  up:set(obj:getDirectionVectorUpXYZ())
  back:set(obj:getVelocityXYZ())
  local groundSpeed = back:length()
  back:setScaled(groundSpeed >= minSpeed and -1 / groundSpeed or 0)
  local nodeCount = (zones.front and #zones.front or 0) + (zones.rear and #zones.rear or 0)
  local extraDrag = ((current.drag or 1) - 1) * 0.5 * airDensity * obj:getRelativeAirDensity() * dragArea * groundSpeed * groundSpeed
  pushZone(zones.front, front, extraDrag / nodeCount, dt)
  pushZone(zones.rear, rear, extraDrag / nodeCount, dt)
end

return M
