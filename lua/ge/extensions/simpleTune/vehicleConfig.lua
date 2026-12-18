-- SimpleTune: reads and writes the mod's own entry in a vehicle's config.
-- The config is kept by the game through resets and respawns.
--
-- Entry: engine = {id, folder, part, name, parts = {slot path -> part name}},
--        originalParts = {slot path -> slot} (see parts/originals.lua)

local M = {}

M.key = "simpleTune"

local function getConfig(vehicleId)
  local data = vehicleId and core_vehicle_manager.getVehicleData(vehicleId)
  return data and data.config or {}
end

-- A copy, so changing it has no effect until it is saved.
function M.getEntry(vehicleId)
  return deepcopy(getConfig(vehicleId)[M.key] or {})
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

-- Rebuilds the vehicle in place with other tuning values. vars replaces all of them.
function M.saveVars(vehicleId, vars)
  core_vehicle_partmgmt.setConfig({vars = vars}, true, vehicleId)
end

return M
