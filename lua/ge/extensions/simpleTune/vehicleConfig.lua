-- SimpleTune: reads and writes the mod's own entry in a vehicle's config.
-- The config is kept by the game through resets and respawns.
--
-- Entry: engine = {id, folder, part, name, mod, parts = {slot path -> part name}},
--                 mod is the title of the mod it comes from, nil if it is the game's own
--        gearbox = {id, folder, part, name, mod}, the swapped gearbox, the same way
--        kits = {turbocharger = {id, folder, part, name, mod}, supercharger = ...} (see boostKits.lua)
--        originalParts = {slot path -> slot} (see parts/originals.lua)

local M = {}

M.key = "simpleTune"

local maxLevels = 50 -- slots inside slots; the game goes no deeper either

local ownRebuilds = {} -- vehicleId -> how many times this mod has rebuilt the vehicle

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
    name = stringOrNil(request.name), mod = stringOrNil(request.mod)}
  if withParts and type(request.parts) == "table" then
    clean.parts = {}
    for path, partName in pairs(request.parts) do
      if type(path) == "string" and type(partName) == "string" then clean.parts[path] = partName end
    end
  end
  return clean
end

-- A copy of a remembered slot (see parts/originals.lua) and what is inside it, nil if it is
-- not one.
local function cleanSlot(slot, level)
  if type(slot) ~= "table" or type(slot.path) ~= "string" or level > maxLevels then return nil end
  local clean = {path = slot.path, chosenPartName = stringOrNil(slot.chosenPartName)}
  if type(slot.children) == "table" then
    clean.children = {}
    for name, child in pairs(slot.children) do
      if type(name) == "string" then clean.children[name] = cleanSlot(child, level + 1) end
    end
  end
  return clean
end

-- The entry comes from a car config, which may be a shared .pc file edited by hand. Returns a
-- copy with every section of the expected type; anything else is left out.
function M.clean(entry)
  if type(entry) ~= "table" then return {} end
  local clean = {engine = cleanPart(entry.engine, true), gearbox = cleanPart(entry.gearbox)}
  if type(entry.kits) == "table" then
    clean.kits = {}
    for kind, kit in pairs(entry.kits) do
      if type(kind) == "string" then clean.kits[kind] = cleanPart(kit) end
    end
  end
  if type(entry.originalParts) == "table" then
    clean.originalParts = {}
    for path, slot in pairs(entry.originalParts) do
      if type(path) == "string" then clean.originalParts[path] = cleanSlot(slot, 1) end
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

local function configFileOrNil(value)
  return type(value) == "string" and value:match("%.pc$") and value or nil
end

-- The configuration file a vehicle was spawned from, for example from the vehicle
-- selector. Nil once its parts have been changed, by SimpleTune or in the game's menu.
function M.getConfigFile(vehicleId)
  local vehicle = vehicleId and getObjectByID(vehicleId)
  return configFileOrNil(vehicle and vehicle.partConfig)
end

-- The configuration file a vehicle once came from. The game keeps it in the config through
-- every rebuild, so it is still known after the parts have changed. Nil if the car was
-- made without a file, for example by a mission or another mod.
local function getOriginFile(vehicleId)
  return configFileOrNil(getConfig(vehicleId).partConfigFilename)
end

-- A tune belongs to one car. Picking another model, or another configuration of the
-- same model, gives a fresh car, while a rebuild with other parts is still the same
-- one. tune: {model, configFile, originFile, rebuild} as remember() left it, nil if there
-- is none yet.
--
-- Another car can get the same ID, and a car without any configuration file can't be told
-- from another one of its model. Such a car only counts as the same right after a rebuild
-- this mod asked for itself. In every other case the answer is false, and the caller starts
-- from what the car itself reports as applied.
function M.isSameCar(tune, vehicleId)
  local vehicle = getObjectByID(vehicleId)
  if not tune or not vehicle or tune.model ~= vehicle.JBeam then return false end
  local file = M.getConfigFile(vehicleId)
  if file then return file == tune.configFile end
  local origin = getOriginFile(vehicleId)
  if origin or tune.originFile then return origin == tune.originFile end
  return ownRebuilds[vehicleId] ~= nil and ownRebuilds[vehicleId] ~= tune.rebuild
end

-- For onVehicleReplaced: true if the game has put the same car in its own place, as its livery
-- editor and the career's repair shop do. Such a car brings its whole config along, one that the
-- player picks comes from a file.
function M.isPutBack(tune, vehicleId)
  return M.getConfigFile(vehicleId) == nil and M.isSameCar(tune, vehicleId)
end

-- Notes in the tune which car it belongs to now, for the next isSameCar.
function M.remember(tune, vehicleId)
  tune.configFile, tune.originFile, tune.rebuild = M.getConfigFile(vehicleId), getOriginFile(vehicleId), ownRebuilds[vehicleId]
end

-- What the car is built from, as one text: the same after a respawn, another one with any other part
-- or swap, or in another car.
function M.getBuildKey(vehicleId)
  local entry, words = M.getEntry(vehicleId), {}
  local function add(name, value) table.insert(words, string.format("%s=%s", tostring(name), tostring(value or ""))) end
  local function addSlot(slot, level)
    if type(slot) ~= "table" or level > maxLevels then return end
    add(slot.path, slot.chosenPartName)
    for _, child in pairs(type(slot.children) == "table" and slot.children or {}) do addSlot(child, level + 1) end
  end
  addSlot(getConfig(vehicleId).partsTree, 1)
  add("engine", entry.engine and entry.engine.id)
  for path, partName in pairs(entry.engine and entry.engine.parts or {}) do add("engine" .. path, partName) end
  add("gearbox", entry.gearbox and entry.gearbox.id)
  for kind, kit in pairs(entry.kits or {}) do add(kind, kit.id) end
  add("file", getOriginFile(vehicleId))
  table.sort(words)
  return table.concat(words, "|")
end

-- The game's own tuning values (name -> number), for example the wheel alignment. A copy.
function M.getVars(vehicleId)
  return deepcopy(getConfig(vehicleId).vars or {})
end

-- Rebuilds the vehicle in place. Without partsTree or vars, those stay as they are.
function M.save(vehicleId, entry, partsTree, vars)
  core_vehicle_partmgmt.setConfig({[M.key] = entry, partsTree = partsTree, vars = vars}, true, vehicleId)
  ownRebuilds[vehicleId] = (ownRebuilds[vehicleId] or 0) + 1 -- see isSameCar
end

return M
