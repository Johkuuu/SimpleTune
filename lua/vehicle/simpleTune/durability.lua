-- SimpleTune (vehicle side): indestructible engine.
-- Responsibility: while enabled, stop the engine from taking any damage.
-- Damage from before is not repaired; a vehicle reset does that.

local M = {}

local upvalues = require("simpleTune/upvalues")

local min = math.min

-- Every kind of engine damage ends up in one of these functions.
local engineMethods = {"lockUp", "scaleFriction", "scaleFrictionInitial", "scaleOutputTorque",
  "applyDeformGroupDamage", "onBreak", "checkHydroLocking"}
local coolingMethods = {"applyDeformGroupDamageRadiator", "applyDeformGroupDamageOilpan", "applyDeformGroupDamageOilRadiator"}

local heatDamageFields = {"engineBlockOverheatDamage", "oilOverheatDamage", "cylinderWallOverheatDamage"}
-- Just below the point where the game starts adding damage (degrees C).
local maxTemperatures = {engineBlockTemperature = 130, cylinderWallTemperature = 150, oilTemperature = 145, coolantTemperature = 115}

-- The turbo turns its mileage into friction between these two (metres, from the game's turbocharger.lua).
local turboWearStart, turboWearEnd = 30000000, 1000000000

local engine
local stock
local isActive = false
local turboBaseline -- the turbo's damage values when the protection was switched on, nil if they can't be read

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

-- Returns the turbo's damage values {damageFrictionCoef, damageExhaustPowerCoef} and the turbo,
-- nil if there is none or a game update has changed what it reports.
local function getTurboDamage()
  local turbo = engine.turbocharger
  if not turbo or not turbo.isExisting or not turbo.getPartCondition or not turbo.setPartCondition then return nil end
  local _, damage = turbo.getPartCondition()
  if type(damage) ~= "table" or type(damage.damageFrictionCoef) ~= "number" or type(damage.damageExhaustPowerCoef) ~= "number" then return nil end
  return damage, turbo
end

local function setProtection(enabled)
  setMethods(engine, stock.engine, enabled)
  setMethods(engine.thermals, stock.cooling, enabled)
  setMethods(engine.turbocharger, stock.turbo, enabled)
  setMethods(engine.supercharger, stock.supercharger, enabled)
  engine.maxPhysicalAV = enabled and math.huge or stock.maxPhysicalAV -- no over-rev damage
  engine.maxTorqueRating = enabled and -1 or stock.maxTorqueRating    -- the game reads -1 as "no limit"
  turboBaseline = enabled and getTurboDamage() or nil
  if enabled then damageTracker.setDamage("engine", "overTorqueDanger", false) end
end

function M.apply(enabled)
  if enabled == isActive then return end
  isActive = enabled
  setProtection(enabled)
end

-- Gives the engine its own methods and limits back in whatever state this module is.
-- For tuning.lua, which switches a module off after an error; apply(true) starts it again.
function M.cleanup()
  isActive = false
  if engine and stock then setProtection(false) end
end

-- Setting the turbo's damage also sets its wear from mileage, so the mileage it has is passed on.
local function getTurboMileage(turbo)
  local wear = upvalues.find(turbo.setPartCondition, "wearFrictionCoef")
  if type(wear) ~= "number" or wear ~= wear then return 0 end
  return turboWearStart + (min(math.max(wear, 1), 2) - 1) * (turboWearEnd - turboWearStart)
end

-- The turbo never gets worse than it was when the protection was switched on, and is never
-- made better either. If something else repairs it (a vehicle reset), that is the new state to keep.
local function keepTurbo()
  local damage, turbo = getTurboDamage()
  if not damage then return end
  if not turboBaseline then
    turboBaseline = damage
    return
  end
  local isWorse = false
  if damage.damageFrictionCoef > turboBaseline.damageFrictionCoef then isWorse = true else turboBaseline.damageFrictionCoef = damage.damageFrictionCoef end
  if damage.damageExhaustPowerCoef < turboBaseline.damageExhaustPowerCoef then isWorse = true else turboBaseline.damageExhaustPowerCoef = damage.damageExhaustPowerCoef end
  if isWorse then turbo.setPartCondition(getTurboMileage(turbo), turboBaseline) end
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
  keepTurbo()
end

return M
