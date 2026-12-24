-- SimpleTune: builds a donor engine the way the game would build it in its own car.
-- The engine part is treated as a complete "vehicle", so its default sub-parts
-- (intake, turbo, ECU, internals...) and tuning variables are all applied.
-- gearboxDonor.lua builds gearboxes with it the same way.

local M = {}

local engineCheck = require("simpleTune/swap/engineCheck")
local engineWeight = require("simpleTune/index/engineWeight")
local jbeamIO = require("jbeam/io")
local slotSystem = require("jbeam/slotSystem")
local variables = require("jbeam/variables")

local sharedDirectory = "/vehicles/common/"

-- Engine keys that hold the name of another section
local linkedKeys = {"turbocharger", "supercharger", "soundConfig", "soundConfigExhaust"}

-- What the part system itself needs, next to the data the donor is wanted for
local structuralSections = {"slotType", "slots", "slots2", "partName", "variables", "components"}

local function getDirectories(folder)
  local directory = "/vehicles/" .. folder .. "/"
  if directory == sharedDirectory then return {sharedDirectory} end
  return {directory, sharedDirectory}
end

-- Drops every section that is not asked for, such as bodywork and nodes. They are not needed
-- here, and some of them expect variables that only exist in the donor's own car.
-- parts: the part and its sub-parts. wanted: section name -> true.
local function keepSections(parts, wanted)
  for _, name in ipairs(structuralSections) do wanted[name] = true end
  for _, part in ipairs(parts) do
    for name in pairs(part) do
      if not wanted[name] then part[name] = nil end
    end
  end
end

-- extraSection: one more section to keep, for a part that leaves the link to its engine.
local function keepEngineSections(parts, extraSection)
  local wanted = {mainEngine = true}
  if extraSection then wanted[extraSection] = true end
  for _, part in ipairs(parts) do
    for _, key in ipairs(linkedKeys) do
      local name = type(part.mainEngine) == "table" and part.mainEngine[key]
      if name then wanted[name] = true end
    end
  end
  keepSections(parts, wanted)
end

-- Leaves out what could not be worked out without the donor's car: variables ("$name") and
-- changes to a value ("$+name") that none of the donor's parts gives.
local function dropUnresolved(values)
  for key, value in pairs(values) do
    if type(key) == "string" and key:sub(1, 1) == "$" or type(value) == "string" and value:sub(1, 1) == "$" then
      values[key] = nil
    elseif type(value) == "table" then
      dropUnresolved(value)
    end
  end
end

-- choices: slot path -> part name, for every slot that should not get its default part.
local function loadParts(folder, partName, choices)
  local ioCtx = jbeamIO.startLoading(getDirectories(folder))
  if not jbeamIO.getPart(ioCtx, partName) then
    error("part " .. folder .. "/" .. partName .. " was not found")
  end

  local config = {mainPartName = partName, mainPartPath = "/" .. partName, parts = choices or {}, vars = {}}
  return ioCtx, config, slotSystem.findParts(ioCtx, config)
end

-- The part with its default sub-parts and variables, merged into one table.
-- prune(parts) drops what is not needed from the part and its sub-parts, see keepSections.
local function build(folder, partName, choices, prune)
  -- Same steps, in the same order, as loadJbeam in the game's jbeam/loader.lua
  local ioCtx, config, root, journal, componentJournal = loadParts(folder, partName, choices)
  local parts = {root}
  for _, entry in ipairs(journal) do table.insert(parts, entry[2]) end
  prune(parts)
  local vars = variables.getAllVariables(root, journal, config)
  variables.processComponents(root, componentJournal, config, vars)
  variables.processParts(root, journal, config, vars)
  slotSystem.unifyPartJournal(ioCtx, journal)
  return root
end

-- For a part that is no engine but brings one of the linked sections, for example a
-- turbo. key: "turbocharger" or "supercharger". Raises an error if it has none.
function M.resolveSection(folder, partName, key)
  local root = build(folder, partName, nil, function(parts) keepEngineSections(parts, key) end)
  local name = type(root.mainEngine) == "table" and root.mainEngine[key] or key
  local section = root[name]
  if type(section) ~= "table" then error("part " .. folder .. "/" .. partName .. " has no " .. key) end
  return section
end

-- model: the vehicle folder of the car it is for. Raises an error if the engine can't be built.
-- Returns:
--   engine:   the finished "mainEngine" section
--   sections: engine key -> the section it refers to (only those that exist)
--   weight:   in kg, nil if it is not known
function M.resolve(folder, partName, choices, model)
  local weight
  local root = build(folder, partName, choices, function(parts)
    weight = engineWeight.read(parts[1]) -- before its nodes are dropped
    keepEngineSections(parts)
  end)
  local engine = root.mainEngine
  if type(engine) ~= "table" then error("part " .. folder .. "/" .. partName .. " is not an engine") end
  dropUnresolved(engine)
  engineCheck.apply(engine, model)

  local sections = {}
  for _, key in ipairs(linkedKeys) do
    local section = engine[key] and root[engine[key]]
    if type(section) == "table" then
      dropUnresolved(section)
      if engineCheck.isUsable(engine, key, section) then
        sections[key] = section
      else
        log("W", "simpleTune", string.format("The %s of engine %s/%s only works in its own car, so it is left out", key, folder, partName))
      end
    end
  end
  return {engine = engine, sections = sections, weight = weight}
end

-- Returns the engine's slots and fitted parts in the game's parts tree format,
-- and the game's handle for its part files.
function M.getPartsTree(folder, partName, choices)
  local ioCtx, _, _, _, _, tree = loadParts(folder, partName, choices)
  return tree, ioCtx
end

M.build = build
M.dropUnresolved = dropUnresolved
M.keepSections = keepSections

return M
