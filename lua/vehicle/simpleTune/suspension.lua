-- SimpleTune (vehicle side): stiffness, damping, sway bars and ride height.
-- Responsibility: change them while driving, for the front and rear axle.

local M = {}

local suspensionParts = require("simpleTune/suspensionParts")

-- Springs sit closer to the body than the wheels do, so they move less than the body.
-- Measured on a sports car: 0.67 at the front, 0.72 at the rear.
local springTravelPerHeight = 0.7

local axles -- see suspensionParts.lua

-- Must run before anything is changed.
function M.init()
  axles = suspensionParts.read()
end

-- Leaf springs are bent by beams that pull along the leaf (negative preload). Making
-- those longer doesn't lift the car, so such an axle keeps its height.
local function hasAdjustableHeight(axle)
  for _, spring in ipairs(axle.springs) do
    if spring.preload > 0 then return true end
  end
  return #axle.torsionSprings > 0
end

-- Returns which settings each axle has: {front = {stiffness, damping, antiRoll, height}, rear = ...}
function M.getInfo()
  local info = {}
  for name, axle in pairs(axles or {}) do
    local hasSprings = #axle.springs + #axle.torsionSprings > 0
    info[name] = {stiffness = hasSprings, height = hasAdjustableHeight(axle), damping = #axle.dampers > 0, antiRoll = #axle.swayBars > 0}
  end
  return info
end

-- A stiffer spring is compressed less by the weight of the car. The preload is reduced
-- by as much, so the stiffness alone doesn't change the ride height.
local function applySpring(spring, stiffness, damping, height)
  local expansion = spring.springExpansion and spring.springExpansion * stiffness or -1 -- -1 keeps it
  obj:setBeamSpringDamp(spring.id, spring.spring * stiffness, spring.damp * damping, expansion, -1)
  if spring.preload > 0 then
    obj:setBeamLength(spring.id, spring.length * (1 + spring.preload / stiffness) + height * springTravelPerHeight)
  end
end

local function applyTorsionSpring(spring, stiffness, damping, height)
  local direction = spring.angle > 0 and 1 or -1
  obj:setTorsionbarSpringDamp(spring.id, spring.spring * stiffness, spring.damp * damping)
  obj:setTorsionbarPrecompressionAngle(spring.id, spring.angle / stiffness + direction * height / spring.arm)
end

local function applyDamper(damper, damping)
  obj:setBoundedBeamDamp(damper.id, damper.damp * damping, damper.rebound * damping, damper.fast * damping,
    damper.reboundFast * damping, damper.split, damper.splitRebound)
end

local function applyAxle(axle, stiffness, damping, antiRoll, height)
  for _, spring in ipairs(axle.springs) do applySpring(spring, stiffness, damping, height) end
  for _, spring in ipairs(axle.torsionSprings) do applyTorsionSpring(spring, stiffness, damping, height) end
  for _, damper in ipairs(axle.dampers) do applyDamper(damper, damping) end
  for _, bar in ipairs(axle.swayBars) do obj:setTorsionbarSpringDamp(bar.id, bar.spring * antiRoll, bar.damp) end
end

-- settings: see simpleTune/chassisTuner.lua on the GE side
function M.apply(settings)
  if not axles then return end
  for axleName, name in pairs({front = "Front", rear = "Rear"}) do
    applyAxle(axles[axleName], settings["stiffness" .. name] or 1, settings["damping" .. name] or 1,
      settings["antiRoll" .. name] or 1, settings["height" .. name] or 0)
  end
end


return M
