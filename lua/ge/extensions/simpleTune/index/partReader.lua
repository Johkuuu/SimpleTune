-- SimpleTune: decides whether a JBeam part is an engine, a gearbox or a performance part
-- and picks out the few details the mod needs. No file access here.

local M = {}

local enginePower = require("simpleTune/index/enginePower")
local engineWeight = require("simpleTune/index/engineWeight")
local gearboxReader = require("simpleTune/index/gearboxReader")

local engineDevice = "mainEngine" -- every combustion engine of the game uses this name, and so do most mods
local sectionPrefixes = {engineDevice, "turbocharger", "supercharger"}

-- First match wins. "key" is looked up in the part's mainEngine section,
-- "slot" is searched for in its slot type, also inside a word ("oilcooler"). "word" has to stand on
-- its own there ("covet_engine_ecu", "petrol_ecuN52"): "ecu" is a part of "security" too.
local categoryRules = {
  {category = "nitrous", key = "nitrousOxideInjection"},
  {category = "internals", key = "$*maxTorqueRating"},
  {category = "internals", key = "connectingRodDamageThreshold"},
  {category = "ecu", key = "revLimiterRPM"},
  {category = "intake", key = "torqueModIntake"},
  {category = "exhaust", key = "torqueModExhaust"},
  {category = "cooling", key = "radiatorArea"},
  {category = "oilpan", key = "oilpanMaximumSafeG"},
  {category = "nitrous", slot = "n2o"},
  {category = "internals", slot = "internals"},
  {category = "ecu", word = "ecu"},
  {category = "intake", slot = "intake"},
  {category = "exhaust", slot = "header"},
  {category = "exhaust", slot = "exhaust"},
  {category = "exhaust", slot = "exhmanifold"},
  {category = "cooling", slot = "cooler"},
  {category = "cooling", slot = "radiator"},
  {category = "cooling", slot = "radFan"},
}

local function getSlotTypes(part)
  return type(part.slotType) == "table" and part.slotType or {part.slotType}
end

local function isEngine(part)
  if type(part.powertrain) ~= "table" or type(part[engineDevice]) ~= "table" then return false end
  for _, row in ipairs(part.powertrain) do
    if type(row) == "table" and row[1] == "combustionEngine" and row[2] == engineDevice then return true end
  end
  return false
end

local function hasSection(part, prefix)
  for section in pairs(part) do
    if type(section) == "string" and section:sub(1, #prefix) == prefix then return true end
  end
  return false
end

local function affectsEngine(part)
  for _, prefix in ipairs(sectionPrefixes) do
    if hasSection(part, prefix) then return true end
  end
  return false
end

-- Neither behind a letter nor in front of a small one.
local function hasWord(text, word) return text:find("%f[%a]" .. word .. "%f[^%l]") ~= nil end

local function getCategory(part, slotTypes)
  if hasSection(part, "turbocharger") then return "turbocharger" end
  if hasSection(part, "supercharger") then return "supercharger" end
  local engine = type(part[engineDevice]) == "table" and part[engineDevice] or {}
  local slots = table.concat(slotTypes, " ")
  for _, rule in ipairs(categoryRules) do
    if rule.key and engine[rule.key] ~= nil then return rule.category end
    if rule.slot and slots:find(rule.slot, 1, true) then return rule.category end
    if rule.word and hasWord(slots, rule.word) then return rule.category end
  end
  return "other"
end

local superchargerTypes = {screws = true, roots = true, centrifugal = true} -- the ones the game knows

-- pressure: a number, or a tuning variable that is resolved when the unit is built.
local function isWholeSupercharger(unit)
  local pressure = unit.pressurePSIPer1kRPM
  local hasPressure = type(pressure) == "number" or type(pressure) == "string" and pressure:sub(1, 1) == "$"
  return hasPressure and type(unit.type) == "string" and superchargerTypes[unit.type:lower()] == true
end

-- A whole turbo or supercharger, not a part that only adjusts one (an ECU, a wastegate).
-- Only these can be fitted to another engine, see swap/boostKit.lua.
local function isWholeUnit(part, category)
  local unit = part[category]
  if type(unit) ~= "table" then return false end
  if category == "turbocharger" then return type(unit.engineDef) == "table" and type(unit.pressurePSI) == "table" end
  return category == "supercharger" and isWholeSupercharger(unit)
end

-- Returns "engine", "gearbox" or "part" plus the index entry, or nil if not relevant.
-- Part names repeat between vehicles, so an ID is always folder + part name.
function M.read(partName, part, folder, filename)
  if type(part) ~= "table" or not part.slotType or type(part.information) ~= "table" then return nil end
  local entry = {
    id = folder .. "/" .. partName,
    folder = folder,
    part = partName,
    file = filename,
    name = part.information.name,
    slotTypes = getSlotTypes(part),
  }

  if isEngine(part) then
    local engine = part[engineDevice]
    local peaks = enginePower.getPeaks(engine) or {}
    entry.torque = peaks.torque
    entry.powerKW = peaks.powerKW
    entry.weight = engineWeight.read(part)
    entry.maxRPM = tonumber(engine.maxRPM) or tonumber(engine.maxPhysicalRPM) -- nil if it is not a plain number
    entry.fuel = type(engine.requiredEnergyType) == "string" and engine.requiredEnergyType or nil
    return "engine", entry
  elseif gearboxReader.read(part, entry) then
    return "gearbox", entry
  elseif affectsEngine(part) then
    entry.category = getCategory(part, entry.slotTypes)
    entry.isWholeUnit = isWholeUnit(part, entry.category) or nil
    return "part", entry
  end
end

return M
