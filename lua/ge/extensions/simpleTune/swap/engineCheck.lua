-- SimpleTune: checks a donor engine before it goes into the car. What is missing or wrong in it
-- would stop the car's own code in the middle of its start, and leave the car without an engine,
-- gearbox and steering. The checks follow the game's powertrain/combustionEngine.lua.

local M = {}

-- Curves that change the torque a little. The engine also runs without them.
local optionalCurves = {"torqueModMult", "torqueModIntake", "torqueModExhaust", "torqueCompressionBrake"}

-- Code that some engines bring along instead of the game's own.
local codeKeys = {"thermalsLuaFileName", "turbochargerLuaFileName", "superchargerLuaFileName"}

local highestRPM = 100000 -- the game makes a table with a value for each RPM

local function getNumber(value)
  value = tonumber(value)
  return value and value == value and math.abs(value) ~= math.huge and value or nil
end

local function checkRPM(engine, key)
  local rpm = getNumber(engine[key])
  if not rpm or rpm <= 0 or rpm > highestRPM then error("its " .. key .. " is missing or not usable") end
end

-- rows: {rpm, Nm} under a header row.
local function isCurve(rows, leastRows)
  if type(rows) ~= "table" or #rows <= leastRows then return false end
  for i = 2, #rows do
    local rpm, torque = getNumber(type(rows[i]) == "table" and rows[i][1]), getNumber(type(rows[i]) == "table" and rows[i][2])
    if not rpm or not torque or rpm > highestRPM then return false end
  end
  return true
end

-- A car only finds the code of its own vehicle folder and what is shared by all cars.
local function dropForeignCode(engine)
  for _, key in ipairs(codeKeys) do
    local name = engine[key]
    if name ~= nil and not (type(name) == "string" and FS:fileExists("lua/vehicle/" .. name .. ".lua")) then engine[key] = nil end
  end
end

-- Raises an error if the engine can't run in another car.
function M.apply(engine)
  checkRPM(engine, "maxRPM")
  checkRPM(engine, "idleRPM")
  if not isCurve(engine.torque, 2) then error("its torque curve is missing or not usable") end
  for _, key in ipairs(optionalCurves) do
    if not isCurve(engine[key], 1) then engine[key] = nil end
  end
  if not getNumber(engine.friction) and not getNumber(engine.starterTorque) then error("its friction is missing") end
  dropForeignCode(engine)
end

return M
