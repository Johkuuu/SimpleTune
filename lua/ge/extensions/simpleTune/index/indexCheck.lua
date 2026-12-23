-- SimpleTune: checks that a parts index has the layout the rest of the mod counts on.
-- The cache file can be damaged, edited by hand or written by a broken build, and one bad
-- entry in it would otherwise end up in the lists or be kept by the next scan. The scanner
-- uses the same check for what it reads, so a fresh index always passes.
-- See scanner.lua for the layout and partReader.lua for the entries.

local M = {}

local kinds = {engines = "engine", gearboxes = "gearbox", parts = "part"}

local function isText(value) return type(value) == "string" and value ~= "" end
local function isTextOrNil(value) return value == nil or type(value) == "string" end

-- A number the mod can calculate with and show: not infinity, not "not a number".
local function isFiniteOrNil(value)
  return value == nil or type(value) == "number" and value == value and math.abs(value) ~= math.huge
end

-- A name as names.lua can show it: plain text, a number, or a translation entry
-- {txt = text, ctx = {key -> text}}, the form the game's own files use for names with a brand.
function M.isName(value)
  if type(value) == "string" or type(value) == "number" then return true end
  if type(value) ~= "table" or type(value.txt) ~= "string" then return false end
  if value.ctx == nil then return true end
  if type(value.ctx) ~= "table" then return false end
  for key, text in pairs(value.ctx) do
    if type(key) ~= "string" or (type(text) ~= "string" and type(text) ~= "number") then return false end
  end
  return true
end

local function isNameOrNil(value) return value == nil or M.isName(value) end

-- A table whose keys are 1 to n, with every value passing.
local function isList(list, isValid)
  if type(list) ~= "table" then return false end
  local count = 0
  for _ in pairs(list) do count = count + 1 end
  for i = 1, count do
    if not isValid(list[i]) then return false end
  end
  return true
end

local function isRatio(value) return isFiniteOrNil(value) and value ~= nil and value > 0 end

-- kind: "engine", "gearbox" or "part". Returns true, or false and what is wrong.
function M.checkEntry(entry, kind)
  if type(entry) ~= "table" then return false, "it is no table" end
  if not (isText(entry.folder) and isText(entry.part) and isText(entry.file)) then return false, "its folder, part or file is missing" end
  if entry.id ~= entry.folder .. "/" .. entry.part then return false, "its ID does not fit its folder and part" end
  if not isNameOrNil(entry.name) or not isTextOrNil(entry.mod) then return false, "its name or mod is not usable" end
  if not isList(entry.slotTypes, isText) then return false, "its slot types are no list of texts" end
  if kind == "engine" then
    if not (isFiniteOrNil(entry.torque) and isFiniteOrNil(entry.powerKW) and isFiniteOrNil(entry.maxRPM)
      and isFiniteOrNil(entry.weight)) then
      return false, "its torque, power, engine speed or weight is no finite number"
    end
    if not isTextOrNil(entry.fuel) then return false, "its fuel is no text" end
  elseif kind == "gearbox" then
    if not isText(entry.gearboxType) then return false, "its gearbox type is missing" end
    if not isFiniteOrNil(entry.gears) then return false, "its number of gears is no finite number" end
    if entry.ratios ~= nil and not isList(entry.ratios, isRatio) then return false, "its gear ratios are no list of numbers" end
  else
    if not isText(entry.category) then return false, "its category is missing" end
    if entry.isWholeUnit ~= nil and type(entry.isWholeUnit) ~= "boolean" then return false, "its whole unit mark is no boolean" end
    if not isFiniteOrNil(entry.gain) then return false, "its gain is no finite number" end
  end
  return true
end

local function checkFile(filename, file)
  if not isText(filename) or type(file) ~= "table" then return false, "a file entry is no table" end
  if not isText(file.stamp) or not isTextOrNil(file.mod) then return false, "the stamp or mod of " .. filename .. " is no text" end
  for key, kind in pairs(kinds) do
    local problem
    local function isValid(entry)
      local ok, reason = M.checkEntry(entry, kind)
      if ok and (entry.file ~= filename or entry.mod ~= file.mod) then ok, reason = false, "it belongs to another file or mod" end
      problem = problem or reason
      return ok
    end
    if file[key] ~= nil and not isList(file[key], isValid) then
      return false, string.format("%s in %s: %s", key, filename, problem or "they are no list")
    end
  end
  return true
end

local function checkVehicle(folder, info)
  if not isText(folder) or type(info) ~= "table" then return false end
  return isNameOrNil(info.brand) and isNameOrNil(info.name)
end

-- Returns true, or false and what is wrong. One problem anywhere fails the whole index.
function M.check(index)
  if type(index) ~= "table" then return false, "it is no table" end
  if type(index.files) ~= "table" or type(index.vehicles) ~= "table" then return false, "its files or vehicles are missing" end
  if type(index.modsKey) ~= "string" or type(index.looseKey) ~= "string" then return false, "its mods key or loose files key is no text" end
  for filename, file in pairs(index.files) do
    local ok, reason = checkFile(filename, file)
    if not ok then return false, reason end
  end
  for folder, info in pairs(index.vehicles) do
    if not checkVehicle(folder, info) then return false, "the vehicle " .. tostring(folder) .. " is not usable" end
  end
  return true
end

return M
