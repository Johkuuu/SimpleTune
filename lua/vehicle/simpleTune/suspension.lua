-- SimpleTune (vehicle side): stiffness, damping, sway bars and ride height.
-- Responsibility: change them while driving, for the front and rear axle.

local M = {}

local adaptiveSuspension = require("simpleTune/adaptiveSuspension")
local suspensionParts = require("simpleTune/suspensionParts")

-- Springs sit closer to the body than the wheels do, so they move less than the body.
-- Measured on a sports car: 0.67 at the front, 0.72 at the rear.
local springTravelPerHeight = 0.7

-- See settingLimits.lua. The springs' preload is divided by the stiffness, so that must never be 0.
M.limits = {stiffness = {0.1, 10}, damping = {0.1, 10}, antiRoll = {0, 10}, height = {-0.5, 0.5}}

local noMode = {} -- for a damper or sway bar the car's drive modes don't change

local logTag = "simpleTune"

-- See suspensionParts.lua. An axle also holds what was last written to it: isSprung (true if its
-- springs are not at stock), damping and antiRoll (nil at stock).
local axles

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
  local mode = adaptiveSuspension.getDamperMode(damper.id) or noMode
  local splitFactor = mode.beamDampVelocitySplitCoef or 1
  obj:setBoundedBeamDamp(damper.id, damper.damp * damping * (mode.beamDampCoef or 1),
    damper.rebound * damping * (mode.beamDampReboundCoef or 1), damper.fast * damping * (mode.beamDampFastCoef or 1),
    damper.reboundFast * damping * (mode.beamDampReboundFastCoef or 1), damper.split * splitFactor, damper.splitRebound * splitFactor)
end

local function applySwayBar(bar, antiRoll)
  local mode = adaptiveSuspension.getBarMode(bar.id) or noMode
  obj:setTorsionbarSpringDamp(bar.id, bar.spring * antiRoll * (mode.springCoef or 1), bar.damp * (mode.dampCoef or 1))
end

local function applyDampers(axle, damping)
  for _, damper in ipairs(axle.dampers) do applyDamper(damper, damping) end
  axle.damping = damping ~= 1 and damping or nil
end

local function applySwayBars(axle, antiRoll)
  for _, bar in ipairs(axle.swayBars) do applySwayBar(bar, antiRoll) end
  axle.antiRoll = antiRoll ~= 1 and antiRoll or nil
end

-- Nil settings mean stock. What is at stock is left alone and only written once more to undo a
-- tune: a crash can have bent the springs, and writing their length would straighten them.
local function applyAxle(axle, stiffness, damping, antiRoll, height)
  stiffness, damping, antiRoll, height = stiffness or 1, damping or 1, antiRoll or 1, height or 0
  local isSprung = stiffness ~= 1 or damping ~= 1 or height ~= 0
  if isSprung or axle.isSprung then
    for _, spring in ipairs(axle.springs) do applySpring(spring, stiffness, damping, height) end
    for _, spring in ipairs(axle.torsionSprings) do applyTorsionSpring(spring, stiffness, damping, height) end
    axle.isSprung = isSprung
  end
  if damping ~= 1 or axle.damping then applyDampers(axle, damping) end
  if antiRoll ~= 1 or axle.antiRoll then applySwayBars(axle, antiRoll) end
end

-- The game has just set another drive mode, over the tuned dampers and sway bars. It has not
-- touched the springs, so they stay as they are.
local function onDriveMode()
  local ok, err = pcall(function()
    for _, axle in pairs(axles) do
      if axle.damping then applyDampers(axle, axle.damping) end
      if axle.antiRoll then applySwayBars(axle, axle.antiRoll) end
    end
  end)
  if not ok then log("W", logTag, "Could not set the suspension for the car's new drive mode: " .. tostring(err)) end
end

-- Must run before anything is changed.
function M.init()
  axles = suspensionParts.read()
  local ok, err = pcall(adaptiveSuspension.init, onDriveMode)
  if not ok then log("W", logTag, "Could not follow the drive modes of the car's suspension: " .. tostring(err)) end
end

-- settings: see simpleTune/chassisTuner.lua on the GE side
function M.apply(settings)
  if not axles then return end
  for axleName, name in pairs({front = "Front", rear = "Rear"}) do
    applyAxle(axles[axleName], settings["stiffness" .. name], settings["damping" .. name],
      settings["antiRoll" .. name], settings["height" .. name])
  end
end

return M
