-- SimpleTune (vehicle side): the supercharger's boost pressure.
-- Responsibility: read and change it (in PSI), and keep the change through damage.

local M = {}

local min, max, floor = math.min, math.max, math.floor
local upvalues = require("simpleTune/upvalues")

local powerPerPSI = 0.0000087 * 6894.757 -- the game's rule: 1 PSI is about 6% more torque
local superchargerRange = 0.5 -- adjustable from 50% to 150% of the stock pressure

local engine
local supercharger -- {stock, min, max, factor, ratio, lossPerRPM, clutch, engineRPM, curve, lastPressure, getTorqueCoefs}, nil if not fitted

-- How much of the engine's speed the blower's clutch passes on, 0 to 1. The game's own rule.
local function getClutchShare(rpm)
  local clutch = supercharger.clutch
  local engaged = min(max((rpm - clutch.engageRPM) / clutch.engageRange, 0), 1)
  local released = min(max((rpm - clutch.releaseRPM) / clutch.releaseRange, 0), 1)
  return min(engaged, 1 - released)
end

-- The game's list of pressures ends at the stock redline. While driving it goes on with the last
-- one, but here it counts with none at all. Returns that pressure where the list has ended.
local function getMissingPressure(blowerRPM)
  if not supercharger.curve or supercharger.curve[floor(blowerRPM)] then return 0 end
  return supercharger.lastPressure
end

-- What the dyno should expect at a given RPM. Only the pressure part changes, not what it costs
-- to drive the blower.
local function getTorqueCoefs()
  local coefs = supercharger.getTorqueCoefs()
  for key, coef in pairs(coefs) do
    local geared = (key - 1) * getClutchShare(key - 1)
    coef = coef + powerPerPSI * getMissingPressure(geared * supercharger.ratio)
    local gain = coef - 1 + supercharger.lossPerRPM * geared
    if coef ~= 1 then coefs[key] = coef + gain * (supercharger.factor - 1) end
  end
  return coefs
end

local smallestRange = 0.001 -- RPM, so that a clutch without a range doesn't divide by zero

local function readClutch(data, maxRPM)
  local engageRPM = data.clutchEngageRPM or 1000
  local releaseRPM = data.clutchDisengageRPM or maxRPM * 2
  return {
    engageRPM = engageRPM, engageRange = max(data.clutchEngageRange or engageRPM * 0.2, smallestRange),
    releaseRPM = releaseRPM, releaseRange = max(data.clutchDisengageRange or releaseRPM * 0.05, smallestRange)
  }
end

local function initSupercharger(device, data)
  local target = electrics.values.superchargerBoostMax or 0
  if target <= 0 then return nil end
  local update = device.supercharger.updateGFX
  local curve, lastPressure = upvalues.find(update, "pressureCurve"), upvalues.find(update, "lastDefinedPressure")
  if type(curve) ~= "table" or type(lastPressure) ~= "number" then curve, lastPressure = nil, nil end
  return {
    stock = target, min = target * (1 - superchargerRange), max = target * (1 + superchargerRange), factor = 1,
    ratio = data.gearRatio or 1, lossPerRPM = (data.crankLossPer1kRPM or 5) * 0.001 * (data.gearRatio or 1),
    clutch = readClutch(data, device.maxRPM), engineRPM = device.maxRPM, curve = curve, lastPressure = lastPressure,
    getTorqueCoefs = device.supercharger.getTorqueCoefs
  }
end

-- The damage factor without the tuned boost: 1 for a healthy unit.
local function getHealth()
  local _, condition = engine.supercharger.getPartCondition()
  local coef = condition and condition.damagePressureCoef
  return coef and coef / supercharger.factor or 1
end

local gameApplyDamage -- the game's own damage handler of the supercharger

-- The game's damage handler clamps the damage factor to at most 1, which would drop the
-- tuned boost on the first knock. So damage is applied to the untuned factor, and the
-- boost is scaled again afterwards. The game calls it through the device table.
local function applyDamage(amount)
  if not supercharger then return gameApplyDamage(amount) end
  local unit = engine.supercharger
  local health = getHealth()
  unit.setPartCondition(0, {damagePressureCoef = health})
  gameApplyDamage(amount)
  local _, condition = unit.getPartCondition()
  health = condition and condition.damagePressureCoef or health
  unit.setPartCondition(0, {damagePressureCoef = health * supercharger.factor})
end

-- data: the supercharger's jbeam section. Called again for the same engine it keeps what it has
-- read the first time, as the boost can be tuned by then.
function M.init(device, data)
  if supercharger and engine == device and device.supercharger.applyDeformGroupDamage == applyDamage then return end
  engine = device
  supercharger = device.supercharger.isExisting and initSupercharger(device, data) or nil
  local handler = device.supercharger.applyDeformGroupDamage
  if supercharger and type(handler) == "function" and handler ~= applyDamage then
    gameApplyDamage = handler
    device.supercharger.applyDeformGroupDamage = applyDamage
  end
end

-- The supercharger has no boost setting, but its damage factor scales the pressure.
-- Existing damage is kept. Odometer 0 changes no wear: the game never sets the
-- supercharger's wear (its call is commented out in combustionEngine.lua), so it is
-- always new.
-- pressure: in PSI, nil means stock.
function M.apply(pressure, limitRPM)
  if not supercharger then return end
  local health = getHealth()
  local value = pressure and min(max(pressure, supercharger.min), supercharger.max) or supercharger.stock
  supercharger.factor = value / supercharger.stock
  engine.supercharger.setPartCondition(0, {damagePressureCoef = health * supercharger.factor})
  local isStock = supercharger.factor == 1 and limitRPM <= supercharger.engineRPM
  engine.supercharger.getTorqueCoefs = isStock and supercharger.getTorqueCoefs or getTorqueCoefs
  electrics.values.superchargerBoostMax = value
end

-- A vehicle reset puts the factor back to 1.
function M.onReset()
  if supercharger then supercharger.factor = 1 end
end

function M.getRange()
  return supercharger and {stock = supercharger.stock, min = supercharger.min, max = supercharger.max}
end

return M
