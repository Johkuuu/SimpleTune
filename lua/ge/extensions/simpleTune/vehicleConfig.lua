-- SimpleTune: reads and writes the mod's own entry in a vehicle's config.
-- The config is kept by the game through resets and respawns.
--
-- Entry: engine = {id, folder, part, name, parts = {slot path -> part name}},
--        kits = {turbocharger = {id, folder, part, name}, supercharger = ...} (see boostKits.lua)
--        originalParts = {slot path -> slot} (see parts/originals.lua)
--        gearbox = {id}, the swap gearbox (see swapper.lua), nil for the car's own

local M = {}

M.key = "simpleTune"

local function getConfig(vehicleId)
  local data = vehicleId and core_vehicle_manager.getVehicleData(vehicleId)
  return data and data.config or {}
end

local function stringOrNil(value)
  return type(value) == "string" and value or nil
end

-- A copy of a part request ({id, folder, part, name, parts}), nil if it is not a table.
-- folder and part are checked again where a path is made from them (swapper.lua).
local function cleanPart(request, withParts)
  if type(request) ~= "table" then return nil end
  local clean = {id = stringOrNil(request.id), folder = request.folder, part = request.part,
    name = stringOrNil(request.name)}
  if withParts and type(request.parts) == "table" then
    clean.parts = {}
    for path, partName in pairs(request.parts) do
      if type(path) == "string" and type(partName) == "string" then clean.parts[path] = partName end
    end
  end
  return clean
end

-- The entry comes from a car config, which may be a shared .pc file edited by hand. Returns a
-- copy with every section of the expected type; anything else is left out.
function M.clean(entry)
  if type(entry) ~= "table" then return {} end
  local clean = {engine = cleanPart(entry.engine, true)}
  if type(entry.gearbox) == "table" and type(entry.gearbox.id) == "string" then clean.gearbox = {id = entry.gearbox.id} end
  if type(entry.kits) == "table" then
    clean.kits = {}
    for kind, kit in pairs(entry.kits) do
      if type(kind) == "string" then clean.kits[kind] = cleanPart(kit) end
    end
  end
  if type(entry.originalParts) == "table" then
    clean.originalParts = {}
    for path, slot in pairs(entry.originalParts) do
      if type(path) == "string" and type(slot) == "table" then clean.originalParts[path] = deepcopy(slot) end
    end
  end
  if type(entry.originalAlignment) == "table" then
    clean.originalAlignment = {}
    for name, value in pairs(entry.originalAlignment) do
      if type(name) == "string" and type(value) == "number" and value == value and math.abs(value) ~= math.huge then
        clean.originalAlignment[name] = value
      end
    end
  end
  return clean
end

-- A cleaned copy, so changing it has no effect until it is saved.
function M.getEntry(vehicleId)
  return M.clean(getConfig(vehicleId)[M.key])
end

function M.getPartsTree(vehicleId)
  return deepcopy(getConfig(vehicleId).partsTree)
end

-- The configuration file a vehicle was spawned from, for example from the vehicle
-- selector. Nil once its parts have been changed, by SimpleTune or in the game's menu.
function M.getConfigFile(vehicleId)
  local vehicle = vehicleId and getObjectByID(vehicleId)
  local config = vehicle and vehicle.partConfig
  return type(config) == "string" and config:match("%.pc$") and config or nil
end

-- A tune belongs to one car. Picking another model, or another configuration of the
-- same model, gives a fresh car, while a rebuild with other parts is still the same
-- one. tune: {model, configFile}, nil if there is none yet.
function M.isSameCar(tune, vehicleId)
  local vehicle = getObjectByID(vehicleId)
  if not tune or not vehicle or tune.model ~= vehicle.JBeam then return false end
  local file = M.getConfigFile(vehicleId)
  return file == nil or file == tune.configFile
end

-- The game's own tuning values (name -> number), for example the wheel alignment. A copy.
function M.getVars(vehicleId)
  return deepcopy(getConfig(vehicleId).vars or {})
end

-- Rebuilds the vehicle in place. Without partsTree or vars, those stay as they are.
function M.save(vehicleId, entry, partsTree, vars)
  core_vehicle_partmgmt.setConfig({[M.key] = entry, partsTree = partsTree, vars = vars}, true, vehicleId)
end

return M
