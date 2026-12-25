-- SimpleTune: the part of a saved build that goes into a build code, and back.
-- A code comes from a stranger, so only what a build is known to hold is taken over from
-- it, with the right type and a sensible size. Whether a part exists or a value is within
-- its range is checked where they are used, like for any saved build: an alignment value
-- only reaches the car through a setting of a fitted part, limited to that setting's range
-- (steering.lua, getVarsWith and finishAlignment).

local M = {}

local setupCheck = require("simpleTune/setupCheck")

local longestText = 1000 -- slot paths can be long
local longestName = 47 -- in bytes, what the name field on the Presets page holds
local biggestNumber = 1e6
local logTag = "simpleTune"
local valueSections = {"tires", "chassis", "alignment", "body"}

local leftOut = 0 -- values of the current build that did not pass

local function plainText(value)
  if type(value) ~= "string" or #value > longestText then return nil end
  return (value:gsub("%c", " "))
end

-- Keeps the entries with a usable name whose value passes. Nil if the value is no table.
local function plainMap(map, getPlain)
  if type(map) ~= "table" then return nil end
  local plain = {}
  for key, value in pairs(map) do
    if type(key) == "string" and plainText(key) == key then plain[key] = getPlain(value) end
    if plain[key] == nil then leftOut = leftOut + 1 end
  end
  return plain
end

-- Leaves out what no slider can be set to, also infinity and "not a number".
local function plainNumber(value)
  return type(value) == "number" and math.abs(value) <= biggestNumber and value or nil
end

local function tuneValue(value)
  if type(value) == "boolean" then return value end
  return plainNumber(value) or plainText(value)
end

-- An engine, a gearbox or a kit, see builds.lua. Its ID is made again from the folder and the part.
local function plainPart(part)
  if type(part) ~= "table" then return nil end
  return {folder = plainText(part.folder), part = plainText(part.part), name = plainText(part.name), mod = plainText(part.mod),
    parts = plainMap(part.parts, plainText)}
end

-- Cuts a name to what fits, but not in the middle of a character of several bytes.
-- room: bytes to keep free for something behind it, 0 if not given.
local function shorten(name, room)
  local last = longestName - (room or 0)
  if #name <= last then return name end
  while last > 0 and name:byte(last + 1) >= 128 and name:byte(last + 1) < 192 do last = last - 1 end
  return name:sub(1, last)
end

-- setup: a saved setup (see setups.lua) or the content of a code. Returns a new table with
-- only the known fields. The list of part names is left out, as it would double the code.
-- Nil for a setup from before version 0.8.0, which has no build.
function M.reduce(setup)
  local build = setup.build
  if type(build) ~= "table" then return nil end
  leftOut = 0
  local plain = {
    model = plainText(build.model), vehicleName = plainText(build.vehicleName),
    engine = plainPart(build.engine), ownEngine = plainPart(build.ownEngine),
    gearbox = plainPart(build.gearbox),
    kits = plainMap(build.kits, plainPart), carParts = plainMap(build.carParts, plainText),
    otherParts = plainMap(build.otherParts, plainText),
    isElectric = build.isElectric == true or nil
  }
  for _, name in ipairs(valueSections) do plain[name] = plainMap(build[name], plainNumber) end
  local settings = plainMap(setup.settings, tuneValue)
  if leftOut > 0 then
    log("W", logTag, string.format("Left %d values out of a build code: too long, too big or not known", leftOut))
  end
  return {name = plainText(setup.name), engine = plainText(setup.engine), settings = settings, build = plain}
end

-- data: what was read from a code. Returns a setup that is safe to save, or nil.
function M.restore(data)
  local plain = type(data) == "table" and M.reduce(data)
  local setup = plain and setupCheck.clean(plain)
  if not setup or not setup.build then return nil end
  setup.name = shorten(setup.name):match("^%s*(.-)%s*$")
  if setup.name == "" then setup.name = "Shared build" end
  return setup
end

M.shorten = shorten

return M
