-- SimpleTune (vehicle side): the turbo's boost pressure.
-- Responsibility: read and change it (in PSI), next to what the car's drive modes do to it.

local M = {}

local min, max, floor, sqrt = math.min, math.max, math.floor, math.sqrt
local upvalues = require("simpleTune/upvalues")

local rpmToAV = math.pi / 30
local pascalPerPSI = 6894.757
local powerPerPSI = 0.0000087 * pascalPerPSI -- the game's rule: 1 PSI is about 6% more torque
local logTag = "simpleTune"

local engine
local turbo -- {stock, min, max, value, halfRange, modeOffset, curves, data, engineRPM, maxTurboRPM, getTorqueCoefs}, nil if not fitted
local gameSetOffset -- the game's own function that moves the boost, in PSI from stock
local onModeChange -- see init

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
local function getTorqueCoefs()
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
local function applyOffset()
  gameSetOffset(turbo.modeOffset + turbo.value - turbo.stock)
end

-- What the drive modes call instead of the game's own function.
local function setModeOffset(offset)
  if not turbo then return gameSetOffset(offset) end
  turbo.modeOffset = tonumber(offset) or 0
  applyOffset()
  onModeChange()
end

local function shareOffset(unit)
  gameSetOffset = unit.setWastegateOffset
  local pascal = upvalues.find(gameSetOffset, "wastegateOffset")
  turbo.modeOffset = type(pascal) == "number" and pascal / pascalPerPSI or 0
  unit.setWastegateOffset = setModeOffset
end

local function initTurbo(device, data)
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

-- data: the turbo's jbeam section. onModeChange() is called when a drive mode of the car has
-- moved the boost. Called again for the same engine it keeps what it has read the first time: by
-- then the boost can be tuned, and our own function would be taken for the game's.
function M.init(device, data, modeChanged)
  onModeChange = modeChanged
  if turbo and engine == device and device.turbocharger.setWastegateOffset == setModeOffset then return end
  engine = device
  turbo = device.turbocharger.isExisting and initTurbo(device, data) or nil
  if turbo then shareOffset(device.turbocharger) end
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

-- pressure: in PSI, nil means stock.
function M.apply(pressure, limitRPM)
  if not turbo then return end
  turbo.value = pressure and min(max(pressure, turbo.min), turbo.max) or turbo.stock
  applyOffset()
  electrics.values.turboBoostMax = turbo.value
  if not turbo.curves then return end
  extendTurboCurves(limitRPM)
  local isStock = turbo.value == turbo.stock and limitRPM <= turbo.engineRPM
  engine.turbocharger.getTorqueCoefs = isStock and turbo.getTorqueCoefs or getTorqueCoefs
end

-- How far the boost has been moved from stock, by the tune and the drive mode, in PSI.
function M.getOffset()
  return turbo and turbo.modeOffset + turbo.value - turbo.stock or 0
end

function M.getRange()
  return turbo and {stock = turbo.stock, min = turbo.min, max = turbo.max}
end

return M
