-- SimpleTune (vehicle side): indestructible engine.
-- Responsibility: while enabled, stop the engine from taking any damage.
-- Damage from before is not repaired; a vehicle reset does that.

local M = {}

local min = math.min

-- Every kind of engine damage ends up in one of these functions.
local engineMethods = {"lockUp", "scaleFriction", "scaleFrictionInitial", "scaleOutputTorque",
  "applyDeformGroupDamage", "onBreak", "checkHydroLocking"}
local coolingMethods = {"applyDeformGroupDamageRadiator", "applyDeformGroupDamageOilpan", "applyDeformGroupDamageOilRadiator"}

local heatDamageFields = {"engineBlockOverheatDamage", "oilOverheatDamage", "cylinderWallOverheatDamage"}
-- Just below the point where the game starts adding damage (degrees C).
local maxTemperatures = {engineBlockTemperature = 130, cylinderWallTemperature = 150, oilTemperature = 145, coolantTemperature = 115}

local engine
local stock
local isActive = false

-- target is nil if the engine has no such part.
local function saveMethods(target, names)
  local saved = {}
  for _, name in ipairs(target and names or {}) do saved[name] = target[name] end
  return saved
end

-- Switching on remembers the method as it is at that moment, and switching off only
-- puts it back if ours is still in place. That way another mod's change to the same
-- method is neither lost nor undone.
local function setMethods(target, saved, enabled)
  if not target then return end
  for name in pairs(saved) do
    if enabled then
      if target[name] ~= nop then saved[name] = target[name] end
      target[name] = nop
    elseif target[name] == nop then
      target[name] = saved[name]
    end
  end
end

function M.init(device)
  engine = device
  isActive = false
  stock = {
    maxPhysicalAV = device.maxPhysicalAV,
    maxTorqueRating = device.maxTorqueRating,
    engine = saveMethods(device, engineMethods),
    cooling = saveMethods(device.thermals, coolingMethods),
    turbo = saveMethods(device.turbocharger, {"applyDeformGroupDamage"}),
    supercharger = saveMethods(device.supercharger, {"applyDeformGroupDamage"})
  }
end

function M.getLimits()
  return stock.maxPhysicalAV * 30 / math.pi, stock.maxTorqueRating
end

function M.apply(enabled)
  if enabled == isActive then return end
  isActive = enabled
  setMethods(engine, stock.engine, enabled)
  setMethods(engine.thermals, stock.cooling, enabled)
  setMethods(engine.turbocharger, stock.turbo, enabled)
  setMethods(engine.supercharger, stock.supercharger, enabled)
  engine.maxPhysicalAV = enabled and math.huge or stock.maxPhysicalAV -- no over-rev damage
  engine.maxTorqueRating = enabled and -1 or stock.maxTorqueRating    -- the game reads -1 as "no limit"
  if enabled then damageTracker.setDamage("engine", "overTorqueDanger", false) end
end

local turboCheckFrames, turboTimer = 60, 0

-- Called every frame.
function M.update()
  if not isActive then return end
  local thermals = engine.thermals
  if not thermals then return end
  for _, field in ipairs(heatDamageFields) do
    if thermals[field] then thermals[field] = 0 end
  end
  for field, limit in pairs(maxTemperatures) do
    if thermals[field] then thermals[field] = min(thermals[field], limit) end
  end
  -- Hot exhaust gas wears the turbo out slowly, so a look now and then is enough.
  turboTimer = turboTimer + 1
  if turboTimer < turboCheckFrames then return end
  turboTimer = 0
  local turbo = engine.turbocharger
  if turbo and turbo.isExisting and turbo.getPartCondition and turbo.getPartCondition() < 1 then
    turbo.setPartCondition(0, 1)
  end
end

return M
