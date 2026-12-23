-- SimpleTune: decides whether a JBeam part is a gearbox that fits into another car, and
-- picks out the details for the list. No file access here. See swap/gearboxDonor.lua for
-- how the gearbox is built once the player picks it.

local M = {}

local gearboxChain = require("simpleTune/swap/gearboxChain")

local engineName = "mainEngine"
-- Part of the gears of these gearboxes sits in a second box behind it, which stays behind.
local splitTypes = {rangeBox = true, splitShaft = true}

-- Returns the type of the part's gearbox, or nil if it has none that can be used.
local function findType(part)
  local gearboxType
  for _, row in ipairs(type(part.powertrain) == "table" and part.powertrain or {}) do
    if type(row) == "table" and type(row[1]) == "string" then
      if splitTypes[row[1]] then return nil end
      if gearboxChain.isGearbox(row[1]) and row[2] == gearboxChain.gearboxName then gearboxType = row[1] end
      if gearboxChain.isCoupling(row[1]) and row[3] ~= engineName then return nil end -- an electric car's
    end
  end
  return gearboxType
end

-- A ratio can be a tuning variable of the part ("$gear_1"). Its default value then counts.
local function readDefaults(part)
  local defaults = {}
  for _, row in ipairs(type(part.variables) == "table" and part.variables or {}) do
    if type(row) == "table" and type(row[1]) == "string" then defaults[row[1]] = row[5] end
  end
  return defaults
end

local function isUsable(ratio)
  return type(ratio) == "number" and ratio > 0 and ratio < math.huge
end

-- The gears start with the reverse ones, then comes a 0 for neutral. Returns the number of
-- forward gears, and their ratios if all of them are known. Nil if there is no list.
local function readGears(part)
  local ratios = type(part.gearbox) == "table" and part.gearbox.gearRatios
  if type(ratios) ~= "table" then return nil end
  local defaults, count, known, isForward = readDefaults(part), 0, {}, false
  for _, ratio in ipairs(ratios) do
    if type(ratio) == "string" then ratio = defaults[ratio] or ratio end
    if isForward then
      count = count + 1
      if isUsable(ratio) then table.insert(known, ratio) end
    elseif ratio == 0 then
      isForward = true
    end
  end
  if count == 0 then return nil end
  return count, #known == count and known or nil
end

-- Adds gearboxType, gears and ratios to an index entry. Returns false if the part is no
-- gearbox that can be used.
function M.read(part, entry)
  local gearboxType = findType(part)
  if not gearboxType then return false end
  local gears, ratios = readGears(part)
  if not gears and gearboxType ~= "cvtGearbox" then return false end
  entry.gearboxType, entry.gears, entry.ratios = gearboxType, gears, ratios
  return true
end

return M
