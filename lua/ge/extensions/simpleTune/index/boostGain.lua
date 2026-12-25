-- SimpleTune: estimates how much power a turbo or supercharger adds, to sort them by.
-- Responsibility: one number per whole unit in the parts index. It follows the game's
-- own formulas (powertrain/turbocharger.lua and supercharger.lua, getTorqueCoefs) for
-- an engine at 70 to 95 % of its revs, at full throttle and with the unit in good shape.
--
-- It is an estimate for ranking only. The real gain depends on the engine, and for a
-- supercharger on how high that engine revs.

local M = {}

local boostKit = require("simpleTune/swap/boostKit")

local logTag = "simpleTune"
local torquePerPSI = 0.0000087 * 6894.757 -- the game's torque gain per pascal of boost
local avToRPM = 9.549296596425384
local referenceRPM = 6000 -- the engine a supercharger is rated on
local revShares = {0.7, 0.75, 0.8, 0.85, 0.9, 0.95}

-- The game's own blower efficiency: b1 * (share of top speed)^2 + b3.
local blowerCurves = {
  screws = {b1 = 0.3, b3 = 0.7},
  rootsTwisted = {b1 = -0.35, b3 = 1},
  roots = {b1 = -0.55, b3 = 1},
  centrifugal = {b1 = 0.6, b3 = 0.45}
}

local function clamp(value, low, high)
  return math.max(low, math.min(value, high))
end

-- rows: number rows sorted by their first column. Straight lines between the rows.
local function interpolate(rows, x, column)
  local before
  for _, row in ipairs(rows) do
    if type(row) == "table" and tonumber(row[1]) and tonumber(row[column]) then
      if row[1] >= x then
        if not before or row[1] == before[1] then return row[column] end
        return before[column] + (row[column] - before[column]) * (x - before[1]) / (row[1] - before[1])
      end
      before = row
    end
  end
  return before and before[column] or 0
end

-- One pressure, or the highest of one per gear.
local function highestSetting(value)
  if type(value) == "number" then return value end
  local result
  for _, pressure in pairs(type(value) == "table" and value or {}) do
    if type(pressure) == "number" then result = math.max(result or pressure, pressure) end
  end
  return result
end

-- What the wastegate lets through at most, however much more the compressor could do.
function M.getAllowedPSI(turbo)
  local start = highestSetting(turbo.wastegateStart) or 0
  return start + ((highestSetting(turbo.wastegateLimit) or start + 0.01) - start) * 0.5
end

local function turboCoef(turbo, share, mapRPM, allowedPSI)
  local rpm = share * mapRPM
  local exhaust = math.min(interpolate(turbo.engineDef, rpm, 3), 1)
  local drive = 0.9 * share * exhaust * (turbo.maxExhaustPower or 1) - (turbo.frictionCoef or 0.01)
  local turboRPM = math.sqrt(math.max(drive, 0) / (turbo.backPressureCoef or 0.0005)) * avToRPM
  local pressure = math.min(interpolate(turbo.pressurePSI, turboRPM, 2), allowedPSI)
  return 1 + torquePerPSI * pressure * interpolate(turbo.engineDef, rpm, 2)
end

local function clutchShare(supercharger, rpm)
  local engageRPM = supercharger.clutchEngageRPM or 1000
  local engageRange = supercharger.clutchEngageRange or engageRPM * 0.2
  local engage = engageRange > 0 and clamp((rpm - engageRPM) / engageRange, 0, 1) or (rpm >= engageRPM and 1 or 0)
  local releaseRPM = supercharger.clutchDisengageRPM
  if not releaseRPM then return engage end
  local releaseRange = supercharger.clutchDisengageRange or releaseRPM * 0.05
  local release = releaseRange > 0 and clamp(1 - (rpm - releaseRPM) / releaseRange, 0, 1) or (rpm <= releaseRPM and 1 or 0)
  return math.min(engage, release)
end

local function blowerCoef(supercharger, share, curve)
  local ratio = supercharger.gearRatio or 1
  local topRPM = math.max(0, supercharger.maxRPM or math.ceil(referenceRPM * ratio))
  local rpm = share * referenceRPM
  local blowerRPM = rpm * ratio * clutchShare(supercharger, rpm)
  local relative = topRPM > 0 and blowerRPM / topRPM or 0
  local pressure = math.max((curve.b1 * relative * relative + curve.b3) * supercharger.pressurePSIPer1kRPM * 0.001 * blowerRPM, 0)
  return 1 + torquePerPSI * pressure - (supercharger.crankLossPer1kRPM or 5) * 0.001 * blowerRPM
end

local estimators = {}

function estimators.turbocharger(turbo)
  local mapRPM = 0
  for _, row in ipairs(turbo.engineDef) do mapRPM = math.max(mapRPM, type(row) == "table" and tonumber(row[1]) or 0) end
  local allowedPSI = M.getAllowedPSI(turbo)
  local sum = 0
  for _, share in ipairs(revShares) do sum = sum + turboCoef(turbo, share, mapRPM, allowedPSI) end
  return sum / #revShares - 1
end

function estimators.supercharger(supercharger)
  local kind = supercharger.type:lower()
  local curve = blowerCurves[kind == "roots" and supercharger.twistedLobes and "rootsTwisted" or kind]
  if not curve then error("unknown supercharger type " .. kind) end
  local sum = 0
  for _, share in ipairs(revShares) do sum = sum + blowerCoef(supercharger, share, curve) end
  return sum / #revShares - 1
end

-- Sets "gain" on every whole turbo and supercharger: 0.25 means about 25 % more power.
-- A unit that can't be read gets none, and another try with the next scan. Units from the cache are
-- already rated.
-- Must run inside a core_jobsystem job.
function M.addTo(parts, job)
  for _, part in ipairs(parts) do
    if part.isWholeUnit and not part.isRated and estimators[part.category] then
      local ok, gain = pcall(function()
        return estimators[part.category](boostKit.build(part.category, part))
      end)
      if ok and gain == gain and math.abs(gain) ~= math.huge then
        part.gain, part.isRated = math.floor(gain * 1000 + 0.5) / 1000, true
      else
        log("W", logTag, string.format("Could not estimate the gain of %s: %s", tostring(part.id), tostring(gain)))
      end
      job.yield()
    end
  end
end

return M
