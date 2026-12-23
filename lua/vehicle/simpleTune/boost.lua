-- SimpleTune (vehicle side): boost pressure.
-- Responsibility: read and change turbo and supercharger pressure (in PSI).

local M = {}

local min, max, floor, sqrt = math.min, math.max, math.floor, math.sqrt
local upvalues = require("simpleTune/upvalues")

local rpmToAV = math.pi / 30
local pascalPerPSI = 6894.757
local powerPerPSI = 0.0000087 * pascalPerPSI -- the game's rule: 1 PSI is about 6% more torque
local logTag = "simpleTune"
local superchargerRange = 0.5 -- adjustable from 50% to 150% of the stock pressure

local engine
local turbo        -- {stock, min, max, value, halfRange, modeOffset, setOffset, curves, data, engineRPM, maxTurboRPM, getTorqueCoefs}, nil if not fitted
local supercharger -- {stock, min, max, factor, ratio, lossPerRPM, clutch, engineRPM, curve, lastPressure, getTorqueCoefs}, nil if not fitted

local function getData(kind)
  local name = (v.data[engine.name] or {})[kind]
  return name and v.data[name] or {}
end

local function findPeak(points, column)
  local peak = 0
  for _, point in pairs(points or {}) do
    peak = max(peak, type(point) == "table" and tonumber(point[column]) or 0)
  end
  return peak
end

-- What the dyno should expect at a given RPM. The game's own version doesn't know
-- about the changed boost or rev limit. Like the game, it expects the wastegate to
-- settle in the middle of its range, which is half a range below the limit.
local function getTurboCoefs()
  local data, curves = turbo.data, turbo.curves
  local coefs = {}
  for rpm in pairs(engine.torqueCurve) do
    if type(rpm) == "number" and rpm < engine.maxRPM then
      local drive = 0.9 * min(rpm / turbo.engineRPM, 1) * (curves.turboExhaustCurve[rpm] or 1) * (data.maxExhaustPower or 1)
      local turboAV = sqrt(max(drive - (data.frictionCoef or 0.01), 0) / (data.backPressureCoef or 0.0005))
      local turboRPM = floor(min(turboAV / rpmToAV, turbo.maxTurboRPM))
      local pressure = min(curves.turboPressureCurve[turboRPM] or 0, max(turbo.value - turbo.halfRange, 0))
      coefs[rpm] = 1 + powerPerPSI * pressure * (curves.turboEfficiencyCurve[rpm] or 0)
    end
  end
  return coefs
end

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

-- Same for the supercharger: only the pressure part changes, not what it costs to drive it.
local function getSuperchargerCoefs()
  local coefs = supercharger.getTorqueCoefs()
  for key, coef in pairs(coefs) do
    local geared = (key - 1) * getClutchShare(key - 1)
    coef = coef + powerPerPSI * getMissingPressure(geared * supercharger.ratio)
    local gain = coef - 1 + supercharger.lossPerRPM * geared
    if coef ~= 1 then coefs[key] = coef + gain * (supercharger.factor - 1) end
  end
  return coefs
end

local curveNames = {"turboExhaustCurve", "turboEfficiencyCurve"}

-- The game's own curves of the turbo, nil if one of them is not there (any more).
local function findCurves(device)
  local curves = upvalues.find(device.turbocharger.updateFixedStep, "turbo")
  if type(curves) ~= "table" then return nil end
  local pressureType = type(curves.turboPressureCurve) -- the game can keep this one in a C array
  local isWhole = pressureType == "table" or pressureType == "cdata"
  for _, name in ipairs(curveNames) do isWhole = isWhole and type(curves[name]) == "table" end
  if isWhole then return curves end
  log("W", logTag, "The turbo's curves were not found, so its boost can end at the stock rev limit")
  return nil
end

-- The car's drive modes move the boost with the same function as this mod, and each call
-- replaces the one before. So the two are kept apart here and passed on as one sum.
local function shareOffset(device, onModeChange)
  local unit = device.turbocharger
  local pascal = upvalues.find(unit.setWastegateOffset, "wastegateOffset")
  turbo.modeOffset, turbo.setOffset = type(pascal) == "number" and pascal / pascalPerPSI or 0, unit.setWastegateOffset
  unit.setWastegateOffset = function(offset)
    turbo.modeOffset = tonumber(offset) or 0
    turbo.setOffset(turbo.modeOffset + turbo.value - turbo.stock)
    onModeChange()
  end
end

local function initTurbo(device)
  local data = getData("turbocharger")
  local target = electrics.values.turboBoostMax or 0
  local peak = findPeak(data.pressurePSI, 2)
  if peak <= 0 then return nil end
  local wastegateRange = upvalues.find(device.turbocharger.getTorqueCoefs, "maxWastegateRange") -- in pascal
  return {
    stock = target, min = 0, max = max(peak, target), value = target,
    halfRange = type(wastegateRange) == "number" and wastegateRange * 0.5 / pascalPerPSI or 0,
    data = data, engineRPM = device.maxRPM, maxTurboRPM = findPeak(data.pressurePSI, 1),
    curves = findCurves(device),
    getTorqueCoefs = device.turbocharger.getTorqueCoefs
  }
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

local function initSupercharger(device)
  local data = getData("supercharger")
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
local function applySuperchargerDamage(amount)
  if not supercharger then return gameApplyDamage(amount) end
  local unit = engine.supercharger
  local health = getHealth()
  unit.setPartCondition(0, {damagePressureCoef = health})
  gameApplyDamage(amount)
  local _, condition = unit.getPartCondition()
  health = condition and condition.damagePressureCoef or health
  unit.setPartCondition(0, {damagePressureCoef = health * supercharger.factor})
end

-- onModeChange() is called when a drive mode of the car has moved the turbo's boost.
function M.init(device, onModeChange)
  engine = device
  turbo = device.turbocharger.isExisting and initTurbo(device) or nil
  if turbo then shareOffset(device, onModeChange) end
  supercharger = device.supercharger.isExisting and initSupercharger(device) or nil
  local handler = device.supercharger.applyDeformGroupDamage
  if supercharger and type(handler) == "function" and handler ~= applySuperchargerDamage then
    gameApplyDamage = handler
    device.supercharger.applyDeformGroupDamage = applySuperchargerDamage
  end
end

-- The turbo's engine curves end a bit above the stock redline. Without this the
-- boost would vanish as soon as a raised rev limit goes past that.
-- With a lower limit again, the curves go back to their own length.
local function extendTurboCurves(limitRPM)
  turbo.curveLengths = turbo.curveLengths or {}
  local wanted = floor(limitRPM * 1.1)
  for _, name in ipairs(curveNames) do
    local curve = turbo.curves[name]
    if type(curve) == "table" then
      turbo.curveLengths[name] = turbo.curveLengths[name] or #curve
      local own, last = turbo.curveLengths[name], #curve
      for rpm = last + 1, wanted do curve[rpm] = curve[own] end
      for rpm = last, max(own, wanted) + 1, -1 do curve[rpm] = nil end
    end
  end
end

local function applyTurbo(pressure, limitRPM)
  turbo.value = pressure and min(max(pressure, turbo.min), turbo.max) or turbo.stock
  turbo.setOffset(turbo.modeOffset + turbo.value - turbo.stock)
  electrics.values.turboBoostMax = turbo.value
  if not turbo.curves then return end
  extendTurboCurves(limitRPM)
  local isStock = turbo.value == turbo.stock and limitRPM <= turbo.engineRPM
  engine.turbocharger.getTorqueCoefs = isStock and turbo.getTorqueCoefs or getTurboCoefs
end

-- The supercharger has no boost setting, but its damage factor scales the pressure.
-- Existing damage is kept. Odometer 0 changes no wear: the game never sets the
-- supercharger's wear (its call is commented out in combustionEngine.lua), so it is
-- always new.
local function applySupercharger(pressure, limitRPM)
  local health = getHealth()
  local value = pressure and min(max(pressure, supercharger.min), supercharger.max) or supercharger.stock
  supercharger.factor = value / supercharger.stock
  engine.supercharger.setPartCondition(0, {damagePressureCoef = health * supercharger.factor})
  local isStock = supercharger.factor == 1 and limitRPM <= supercharger.engineRPM
  engine.supercharger.getTorqueCoefs = isStock and supercharger.getTorqueCoefs or getSuperchargerCoefs
  electrics.values.superchargerBoostMax = value
end

-- Pressures are in PSI, nil means stock.
function M.apply(turboPSI, superchargerPSI, limitRPM)
  if turbo then applyTurbo(turboPSI, limitRPM) end
  if supercharger then applySupercharger(superchargerPSI, limitRPM) end
end

-- A vehicle reset puts the supercharger's factor back to 1.
function M.onReset()
  if supercharger then supercharger.factor = 1 end
end

-- How far the turbo's boost has been moved from stock, by the tune and the drive mode, in PSI.
function M.getTurboOffset()
  return turbo and turbo.modeOffset + turbo.value - turbo.stock or 0
end

local function describe(source)
  return source and {stock = source.stock, min = source.min, max = source.max}
end

function M.getRanges()
  return {turbo = describe(turbo), supercharger = describe(supercharger)}
end

return M
