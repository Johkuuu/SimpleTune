-- SimpleTune: checks a setup read from the setups file.
-- The file can be damaged or edited by hand, and the rest of the mod relies on the
-- types of these fields. No file access here.

local M = {}

local sections = {"tires", "chassis", "body", "alignment"} -- checked value by value where they are used

local function isText(value) return type(value) == "string" end

-- Keeps only the text -> text pairs. Nil if the value is no table.
local function textMap(value)
  if type(value) ~= "table" then return nil end
  local map = {}
  for key, text in pairs(value) do
    if isText(key) and isText(text) then map[key] = text end
  end
  return map
end

-- Returns false if there is an engine that can't be used.
local function cleanEngine(build, key)
  local engine = build[key]
  if engine == nil then return true end
  if type(engine) ~= "table" or not isText(engine.folder) or not isText(engine.part) then return false end
  engine.id = isText(engine.id) and engine.id or engine.folder .. "/" .. engine.part
  engine.name = isText(engine.name) and engine.name or engine.part
  engine.mod = isText(engine.mod) and engine.mod or nil
  engine.parts = textMap(engine.parts)
  return true
end

-- A swapped gearbox or a kit. Nil if it does not name a part.
local function cleanPart(part)
  if type(part) ~= "table" or not isText(part.folder) or not isText(part.part) then return nil end
  return {id = isText(part.id) and part.id or part.folder .. "/" .. part.part, folder = part.folder, part = part.part,
    name = isText(part.name) and part.name or part.part, mod = isText(part.mod) and part.mod or nil}
end

-- Keeps the turbo and supercharger kits that name a part. Nil if none is left.
local function cleanKits(kits)
  local clean = {}
  for _, kind in ipairs({"turbocharger", "supercharger"}) do
    clean[kind] = cleanPart(type(kits) == "table" and kits[kind])
  end
  return next(clean) ~= nil and clean or nil
end

-- Returns the build, or nil if it can't be trusted to describe a car.
local function cleanBuild(build)
  if type(build) ~= "table" or not isText(build.model) then return nil end
  if not cleanEngine(build, "engine") or not cleanEngine(build, "ownEngine") then return nil end
  build.vehicleName = isText(build.vehicleName) and build.vehicleName or build.model
  build.carParts = textMap(build.carParts) or {}
  build.otherParts = textMap(build.otherParts)
  build.isElectric = build.isElectric == true or nil
  build.gearbox = cleanPart(build.gearbox)
  build.kits = cleanKits(build.kits)
  for _, name in ipairs(sections) do
    if type(build[name]) ~= "table" then build[name] = nil end
  end
  local details = {}
  for _, line in ipairs(type(build.details) == "table" and build.details or {}) do
    if isText(line) then table.insert(details, line) end
  end
  build.details = details
  return build
end

-- Returns the setup with its fields put right, and whether its build had to be left
-- out. Nil if it can't be used at all.
function M.clean(setup)
  if type(setup) ~= "table" or not isText(setup.name) or setup.name == "" or type(setup.settings) ~= "table" then
    return nil
  end
  setup.engine = isText(setup.engine) and setup.engine or nil
  local hadBuild = setup.build ~= nil
  setup.build = cleanBuild(setup.build)
  return setup, hadBuild and setup.build == nil
end

return M
