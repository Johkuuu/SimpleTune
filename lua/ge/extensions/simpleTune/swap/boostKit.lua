-- SimpleTune: fits a turbo or a supercharger from any car to the current engine.
-- Responsibility: build the unit the way the game builds it in its own car, adapt it
-- to this engine and link it to the engine data, in memory. Both kinds can be fitted
-- at once: the game then multiplies their effect (compound charging).
--
-- What is made up: the game's turbo follows engine speed, not gas flow. Its map is
-- therefore stretched to this engine's rev range, and engine size plays no part.
-- A supercharger is driven off the crank, so it is used unchanged.

local M = {}

local donorResolver = require("simpleTune/swap/donorResolver")

local logTag = "simpleTune"

M.kinds = {"turbocharger", "supercharger"}

-- New names, so nothing is mixed with a turbo or supercharger the engine has itself.
local sectionNames = {turbocharger = "simpleTuneKitTurbocharger", supercharger = "simpleTuneKitSupercharger"}

local leastStretch, mostStretch = 0.4, 2.5
local fallbackBoostShare = 0.5 -- of what the compressor can do, for a turbo whose boost is set by its car's ECU
local fallbackInertia = 0.3

-- A value that still names a tuning variable belongs to a part that is not here, for
-- example the ECU of the turbo's own car. Without it the game uses its default.
local function dropUnresolved(section)
  for key, value in pairs(section) do
    if type(value) == "string" and value:sub(1, 1) == "$" then section[key] = nil end
  end
end

-- One pressure, or one per gear.
local function isBoostSetting(value)
  if type(value) == "number" then return true end
  if type(value) ~= "table" or next(value) == nil then return false end
  for _, pressure in pairs(value) do
    if type(pressure) ~= "number" then return false end
  end
  return true
end

-- rows: list of number rows. Returns the highest value in a column, nil if there is none.
local function highest(rows, column)
  local result
  for _, row in ipairs(rows) do
    local value = type(row) == "table" and tonumber(row[column])
    if value then result = math.max(result or value, value) end
  end
  return result
end

-- engineDef rows are {engine rpm, efficiency, exhaust factor}.
local function stretchToEngine(turbo, engine)
  local engineRPM, mapRPM = engine and tonumber(engine.maxRPM), highest(turbo.engineDef, 1)
  if not engineRPM or not mapRPM or mapRPM <= 0 then return end
  local stretch = math.max(leastStretch, math.min(engineRPM / mapRPM, mostStretch))
  for _, row in ipairs(turbo.engineDef) do
    if type(row) == "table" and tonumber(row[1]) then row[1] = tonumber(row[1]) * stretch end
  end
end

local function prepareTurbo(turbo, engine)
  if type(turbo.engineDef) ~= "table" or type(turbo.pressurePSI) ~= "table" then error("it is not a whole turbocharger") end
  if type(turbo.inertia) ~= "number" then turbo.inertia = fallbackInertia end
  local limit = turbo.wastegateLimit
  if not isBoostSetting(limit) then limit, turbo.wastegateLimit = nil, nil end
  if not isBoostSetting(turbo.wastegateStart) then
    local start = math.floor((highest(turbo.pressurePSI, 2) or 0) * fallbackBoostShare + 0.5)
    for _, pressure in pairs(type(limit) == "table" and limit or {limit}) do start = math.min(start, pressure) end
    turbo.wastegateStart = start
  end
  stretchToEngine(turbo, engine)
end

local function prepareSupercharger(supercharger)
  if type(supercharger.type) ~= "string" or type(supercharger.pressurePSIPer1kRPM) ~= "number" then
    error("it is not a whole supercharger")
  end
end

local prepare = {turbocharger = prepareTurbo, supercharger = prepareSupercharger}

-- The unit's data, ready to use. request: {folder, part}. engine: the "mainEngine" data
-- it is fitted to, or nil to leave a turbo's map as it is. Raises an error if it can't
-- be built.
function M.build(kind, request, engine)
  local section = deepcopy(donorResolver.resolveSection(request.folder, request.part, kind))
  dropUnresolved(section)
  prepare[kind](section, engine)
  return section
end

local function fit(vehicle, kind, request)
  vehicle[sectionNames[kind]] = M.build(kind, request, vehicle.mainEngine)
  vehicle.mainEngine[kind] = sectionNames[kind]
end

-- vehicle: the game's vehicle data while it is being assembled, with a combustion engine.
-- kits: kind -> {folder, part, name}, already checked by the caller.
-- Returns kind -> {applied, name}. A unit that can't be fitted leaves the engine as it was.
function M.apply(vehicle, kits)
  local results = {}
  for _, kind in ipairs(M.kinds) do
    local request = kits[kind]
    if request then
      local ok, err = pcall(fit, vehicle, kind, request)
      results[kind] = {applied = ok, id = request.id, name = request.name}
      if ok then
        log("I", logTag, string.format("Fitted the %s %s/%s", kind, request.folder, request.part))
      else
        log("E", logTag, string.format("Could not fit the %s %s/%s: %s", kind, request.folder, request.part, tostring(err)))
      end
    end
  end
  return results
end

return M
