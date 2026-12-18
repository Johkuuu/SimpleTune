-- SimpleTune: builds a donor engine the way the game would build it in its own car.
-- The engine part is treated as a complete "vehicle", so its default sub-parts
-- (intake, turbo, ECU, internals...) and tuning variables are all applied.

local M = {}

local jbeamIO = require("jbeam/io")
local slotSystem = require("jbeam/slotSystem")
local variables = require("jbeam/variables")

local sharedDirectory = "/vehicles/common/"

-- Engine keys that hold the name of another section
local linkedKeys = {"turbocharger", "supercharger", "soundConfig", "soundConfigExhaust"}

-- What the part system itself needs, next to the engine data
local structuralSections = {"slotType", "slots", "slots2", "partName", "variables", "components", "mainEngine"}

local function getDirectories(folder)
  local directory = "/vehicles/" .. folder .. "/"
  if directory == sharedDirectory then return {sharedDirectory} end
  return {directory, sharedDirectory}
end

-- Bodywork, nodes and gearboxes are dropped. They are not needed here, and some of
-- them expect variables that only exist in the donor's own car.
local function keepEngineSections(root, journal)
  local parts = {root}
  for _, entry in ipairs(journal) do table.insert(parts, entry[2]) end

  local wanted = {}
  for _, name in ipairs(structuralSections) do wanted[name] = true end
  for _, part in ipairs(parts) do
    for _, key in ipairs(linkedKeys) do
      local name = type(part.mainEngine) == "table" and part.mainEngine[key]
      if name then wanted[name] = true end
    end
  end
  for _, part in ipairs(parts) do
    for name in pairs(part) do
      if not wanted[name] then part[name] = nil end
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

-- Raises an error if the engine can't be built. Returns:
--   engine:   the finished "mainEngine" section
--   sections: engine key -> the section it refers to (only those that exist)
function M.resolve(folder, partName, choices)
  -- Same steps, in the same order, as loadJbeam in the game's jbeam/loader.lua
  local ioCtx, config, root, journal, componentJournal = loadParts(folder, partName, choices)
  keepEngineSections(root, journal)
  local vars = variables.getAllVariables(root, journal, config)
  variables.processComponents(root, componentJournal, config, vars)
  variables.processParts(root, journal, config, vars)
  slotSystem.unifyPartJournal(ioCtx, journal)

  local engine = root.mainEngine
  if type(engine) ~= "table" or not engine.torque or not engine.maxRPM then
    error("part " .. folder .. "/" .. partName .. " is not a usable engine")
  end

  local sections = {}
  for _, key in ipairs(linkedKeys) do
    local section = engine[key] and root[engine[key]]
    if type(section) == "table" then sections[key] = section end
  end
  return {engine = engine, sections = sections}
end

-- Returns the engine's slots and fitted parts in the game's parts tree format,
-- and the game's handle for its part files.
function M.getPartsTree(folder, partName, choices)
  local ioCtx, _, _, _, _, tree = loadParts(folder, partName, choices)
  return tree, ioCtx
end

return M
