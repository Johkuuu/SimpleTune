-- SimpleTune (vehicle side): the car's weight and where it sits.
-- Responsibility: make the body lighter or heavier and move weight between the axles.

local M = {}

local bodyNodes = require("simpleTune/bodyNodes")
local nodeLoads = require("simpleTune/nodeLoads")

local minFactor, maxFactor = 0.3, 3 -- limits for moving weight, for a single node
local lightestScale = 0.1       -- every node is at its limit by then, see nodeLoads.lua
local heaviestScale = 4
local steepestSlope = 3         -- per meter
local searchSteps = 20
local reachMargin = 0.85

-- What has to pass after the car appeared or was reset: seconds, and frames in which it was not paused.
local settleTime, settleFrames = 1, 3

local startTime     -- os.clock() when the car appeared, or was reset before its weight was changed
local frames = 0    -- counted from then on
local isChanged     -- true once the weight has been changed
local waiting       -- settings that came too early, see M.update
local nodes         -- see bodyNodes.readNodes and nodeLoads.lua
local bodyMass      -- kg, stock
local wheelMass     -- kg
local fixedMass     -- kg, everything that is not changed here: wheels, fuel and so on
local center        -- y of the body's center of mass
local spread        -- sum of mass * (distance to the center)^2
local wheelbase     -- y of the front axle minus y of the rear axle, nil with one axle
local frontShare    -- share of the stock weight that rests on the front wheels
local info          -- what getInfo returns

local function readBody(bodyNodeList)
  nodes = bodyNodeList
  bodyMass, center, spread = 0, 0, 0
  for _, node in ipairs(nodes) do
    bodyMass, center = bodyMass + node.mass, center + node.mass * node.y
  end
  if bodyMass <= 0 then return end
  center = center / bodyMass
  for _, node in ipairs(nodes) do spread = spread + node.mass * (node.y - center) ^ 2 end

  local front, rear = bodyNodes.readAxles()
  wheelbase = front and rear and math.abs(front - rear) > 0.5 and front - rear or nil
  -- The wheels' own weight is split evenly, which is close enough for a display.
  frontShare = wheelbase and (bodyMass * (center - rear) / wheelbase + wheelMass * 0.5) / (bodyMass + wheelMass) or nil
end

-- A node's weight when the body is "scale" times as heavy and gets "slope" heavier per
-- meter along +y (towards the rear), as far as the node's limits allow.
local function getNodeMass(node, scale, slope)
  local factor = math.min(math.max(1 + slope * (node.y - center), minFactor), maxFactor)
  return math.max(node.mass * scale * factor, node.minMass)
end

-- Returns the body's weight and its weight times position (kg, kg * m).
local function getMass(scale, slope)
  local mass, moment = 0, 0
  for _, node in ipairs(nodes) do
    local nodeMass = getNodeMass(node, scale, slope)
    mass, moment = mass + nodeMass, moment + nodeMass * node.y
  end
  return mass, moment
end

-- Some nodes can't follow (see nodeLoads.lua), so the others have to change more.
local function findScale(weight, slope)
  local low, high = lightestScale, heaviestScale
  for _ = 1, searchSteps do
    local middle = (low + high) * 0.5
    if getMass(middle, slope) > weight * bodyMass then high = middle else low = middle end
  end
  return high
end

-- Finds the slope that puts "balance" more of the car's total weight on the front
-- wheels while the body keeps its weight. Returns scale, slope.
local function findShape(weight, balance)
  if not wheelbase or spread <= 0 or balance == 0 then return findScale(weight, 0), 0 end
  local target = weight * bodyMass * center + balance * (fixedMass + weight * bodyMass) * wheelbase
  local low, high = -steepestSlope, steepestSlope
  for _ = 1, searchSteps do
    local middle = (low + high) * 0.5
    local _, moment = getMass(findScale(weight, middle), middle)
    if moment > target then high = middle else low = middle end
  end
  local slope = (low + high) * 0.5
  return findScale(weight, slope), slope
end

local shape = {} -- {weight, balance, scale, slope}: the last search and its result

-- How far the weight can move at stock weight with the given slope, as a share of the
-- car's weight. Somewhat less than calculated, as some nodes turn out to be managed by the game.
local function getReach(slope)
  local _, moment = getMass(findScale(1, slope), slope)
  return (moment - bodyMass * center) / ((fixedMass + bodyMass) * wheelbase) * reachMargin
end

local function readInfo()
  if bodyMass <= 0 then return nil end
  local weight = {body = bodyMass, wheels = wheelMass, minWeight = getMass(lightestScale, 0) / bodyMass}
  if wheelbase and spread > 0 then
    local reachA, reachB = getReach(-steepestSlope), getReach(steepestSlope)
    weight.frontShare = frontShare
    weight.balanceMin, weight.balanceMax = math.min(reachA, reachB, 0), math.max(reachA, reachB, 0)
  end
  return {weight = weight}
end

-- Must run before anything is changed.
function M.init()
  shape.weight = nil
  wheelMass = bodyNodes.readWheelMass()
  local bodyNodeList = bodyNodes.readNodes()
  nodeLoads.setMinMasses(bodyNodeList)
  readBody(bodyNodeList)
  fixedMass = wheelMass
  info = readInfo()
  startTime, frames, isChanged, waiting = os.clock(), 0, false, nil
end

-- Returns {weight = {body, wheels, frontShare, minWeight, balanceMin, balanceMax}}: kg,
-- kg, 0 to 1 (nil if it can't be moved), how light the body can get (1 = stock), and
-- how much of the weight can move to the front wheels (negative: to the rear).
-- The same each time, also once the first change has left out the nodes the game manages.
function M.getInfo() return info end

local function isSettled() return frames >= settleFrames and os.clock() - startTime >= settleTime end

-- settings: see simpleTune/bodyTuner.lua on the GE side
function M.apply(settings)
  waiting = nil
  if not bodyMass or bodyMass <= 0 then return end
  if not isChanged then
    -- Too early to tell which nodes the game manages.
    if not isSettled() then
      waiting = settings
      return
    end
    readBody(bodyNodes.withoutGameManaged(nodes))
    shape.weight = nil
    fixedMass = bodyNodes.readTotalMass() - bodyMass
    isChanged = true
    if bodyMass <= 0 then return end
  end
  -- The search is slow, and the settings also arrive when only the aero has changed.
  local weight, balance = settings.weight or 1, settings.balance or 0
  if shape.weight ~= weight or shape.balance ~= balance then
    shape.weight, shape.balance = weight, balance
    shape.scale, shape.slope = findShape(weight, balance)
  end
  local scale, slope = shape.scale, shape.slope
  for _, node in ipairs(nodes) do obj:setNodeMass(node.id, getNodeMass(node, scale, slope)) end
end

-- Right after a reset the game reports the weights from the car's files for all nodes, also for those
-- it manages itself. Taking these for free ones made the car too light and its physics unstable.
function M.onReset()
  if not isChanged then startTime, frames = os.clock(), 0 end
end

-- Settings that came too early are applied as soon as the car is ready for them. The second try of
-- moduleRunner.lua is not enough: it counts the game's time, which can run ahead of the clock
-- right after a rebuild.
function M.update(dt)
  if isChanged then return end
  if dt > 0 then frames = frames + 1 end
  if waiting and isSettled() then M.apply(waiting) end
end

return M
