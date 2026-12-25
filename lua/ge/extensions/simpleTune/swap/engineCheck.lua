-- SimpleTune: checks a donor engine before it goes into the car. What is missing or wrong in it
-- would stop the car's own code in the middle of its start, and leave the car without an engine,
-- gearbox and steering. The checks follow the game's powertrain/combustionEngine.lua.

local M = {}

local vehicleCode = require("simpleTune/swap/vehicleCode")

-- Curves that change the torque a little. The engine also runs without them.
local optionalCurves = {"torqueModMult", "torqueModIntake", "torqueModExhaust", "torqueCompressionBrake"}

-- Code that some engines bring along instead of the game's own.
local codeKeys = {"thermalsLuaFileName", "turbochargerLuaFileName", "superchargerLuaFileName"}

local highestRPM = 100000 -- the game makes a table with a value for each RPM
local leastRows = 3 -- a header and two points, with less the game makes no curve

local function getNumber(value)
  value = tonumber(value)
  return value and value == value and math.abs(value) ~= math.huge and value or nil
end

local function checkRPM(engine, key)
  local rpm = getNumber(engine[key])
  if not rpm or rpm <= 0 or rpm > highestRPM then error("its " .. key .. " is missing or not usable") end
  return rpm
end

-- The rev limiter may lie above maxRPM: the big truck engines of the game come that way, and the
-- limiter then counts. Below the idle revs either of the two would keep the engine from running.
local function checkRevs(engine)
  local idle, highest = checkRPM(engine, "idleRPM"), checkRPM(engine, "maxRPM")
  if engine.hasRevLimiter ~= false and engine.revLimiterRPM ~= nil then highest = math.min(highest, checkRPM(engine, "revLimiterRPM")) end
  if idle >= highest then error("it idles at or above its highest revs") end
end

-- rows: {rpm, Nm} under a header row.
local function isCurve(rows)
  if type(rows) ~= "table" or #rows < leastRows then return false end
  for i = 2, #rows do
    local rpm, torque = getNumber(type(rows[i]) == "table" and rows[i][1]), getNumber(type(rows[i]) == "table" and rows[i][2])
    if not rpm or not torque or rpm > highestRPM then return false end
  end
  return true
end

local function dropForeignCode(engine, model)
  for _, key in ipairs(codeKeys) do
    if engine[key] ~= nil and not vehicleCode.exists(engine[key], model) then engine[key] = nil end
  end
end

-- What the game's own code can't start without.
local unitChecks = {
  turbocharger = function(unit)
    return type(unit.engineDef) == "table" and type(unit.pressurePSI) == "table" and type(unit.inertia) == "number"
  end,
  supercharger = function(unit) return type(unit.type) == "string" and type(unit.pressurePSIPer1kRPM) == "number" end
}

-- key: what the unit is to the engine, for example "turbocharger". False if it was made for code
-- that this car doesn't have. Call it after apply.
function M.isUsable(engine, key, unit)
  return unitChecks[key] == nil or engine[key .. "LuaFileName"] ~= nil or unitChecks[key](unit)
end

-- model: the vehicle folder of the car the engine goes into. Raises an error if the engine can't
-- run in it.
function M.apply(engine, model)
  checkRevs(engine)
  if not isCurve(engine.torque) then error("its torque curve is missing or not usable") end
  for _, key in ipairs(optionalCurves) do
    if not isCurve(engine[key]) then engine[key] = nil end
  end
  if not getNumber(engine.friction) and not getNumber(engine.starterTorque) then error("its friction is missing") end
  dropForeignCode(engine, model)
end

return M
