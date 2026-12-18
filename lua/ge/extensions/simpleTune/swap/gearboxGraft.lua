-- SimpleTune: puts a swap gearbox (the ZF 8HP70, see zf8hp70.lua) in place of the
-- car's own, in the vehicle data the game is assembling. Nothing is written to disk.
-- The car's gearbox becomes an automatic gearbox, its clutch (if any) a torque
-- converter, and the vehicleController gets the 8HP shift logic. Parts behind the
-- gearbox (transfer case, differentials) stay as they are.

local M = {}

local engineStats = require("simpleTune/swap/engineStats")

local converterName = "torqueConverter" -- the name the game's automatic gearbox logic looks for
local gearboxTypes = {manualGearbox = true, automaticGearbox = true, dctGearbox = true, cvtGearbox = true, sequentialGearbox = true}
local couplingTypes = {frictionClutch = true, torqueConverter = true, centrifugalClutch = true}

-- vehicleController values that belong to the old gearbox and would confuse the new one.
local controllerWords = {"shift", "clutch", "gear", "torqueconverter", "cvt", "automatic", "launch", "revmatch", "dct", "sequential"}

-- Keys that tie a section to the car's body: nodes, damage and break beams.
local function isMountKey(key)
  return key == "breakTriggerBeam" or key:find(":", 1, true) ~= nil or key:find("_nodes$") ~= nil
    or key:find("^deformGroups") ~= nil
end

local function mountKeysOf(section)
  local kept = {}
  for key, value in pairs(type(section) == "table" and section or {}) do
    if type(key) == "string" and isMountKey(key) then kept[key] = value end
  end
  return kept
end

local function findRow(vehicle, name)
  for _, row in pairs(vehicle.powertrain or {}) do
    if type(row) == "table" and row.name == name then return row end
  end
end

local function renameInputs(vehicle, from, to)
  for _, row in pairs(vehicle.powertrain) do
    if type(row) == "table" and row.inputName == from then row.inputName = to end
  end
end

-- Returns the device that will become the torque converter, adding one if the
-- gearbox takes its drive straight from the engine (dual-clutch gearboxes).
local function prepareCoupling(vehicle, gearboxRow)
  if gearboxRow.inputName == "mainEngine" then
    local row = {type = converterName, name = converterName, inputName = "mainEngine", inputIndex = gearboxRow.inputIndex or 1}
    table.insert(vehicle.powertrain, row)
    gearboxRow.inputName, gearboxRow.inputIndex = converterName, 1
    return row, {}
  end
  local row = findRow(vehicle, gearboxRow.inputName)
  if not row or row.inputName ~= "mainEngine" or not couplingTypes[row.type] then
    error("the gearbox is not connected to the engine in a way the swap gearbox can replace")
  end
  local oldSection = vehicle[row.name]
  if row.name ~= converterName then
    if findRow(vehicle, converterName) then error("the car already has another torque converter") end
    renameInputs(vehicle, row.name, converterName)
    row.name = converterName
  end
  row.type = converterName
  return row, oldSection
end

local function findControllerSection(vehicle)
  for _, row in pairs(vehicle.controller or {}) do
    if type(row) == "table" and row.fileName == "vehicleController" then
      local name = row.name or "vehicleController"
      vehicle[name] = type(vehicle[name]) == "table" and vehicle[name] or {}
      return vehicle[name]
    end
  end
  error("the car has no vehicleController")
end

-- The shifter animations of a manual or sequential gearbox refuse an automatic one and
-- log an error, so they are left out. The lever just stays still.
local leverControllers = {["propAnimation/hPattern"] = true, ["propAnimation/sequentialLever"] = true}

local function removeLeverControllers(vehicle)
  for key, row in pairs(vehicle.controller or {}) do
    if type(row) == "table" and leverControllers[row.fileName] then vehicle.controller[key] = nil end
  end
end

local function setController(section, data)
  for key in pairs(section) do
    local lower = type(key) == "string" and key:lower() or ""
    for _, word in ipairs(controllerWords) do
      if lower:find(word, 1, true) then section[key] = nil break end
    end
  end
  for key, value in pairs(data.controller) do section[key] = value end
end

-- vehicle: the game's vehicle data while it is assembled. data: e.g. zf8hp70.lua.
function M.apply(vehicle, data)
  local engineRow = findRow(vehicle, "mainEngine")
  if not engineRow or engineRow.type ~= "combustionEngine" then error("the car has no combustion engine") end
  local gearboxRow = findRow(vehicle, "gearbox")
  if not gearboxRow or not gearboxTypes[gearboxRow.type] then error("the car has no gearbox the swap gearbox can replace") end
  local controller = findControllerSection(vehicle)

  local ok, stats = pcall(engineStats.measure, vehicle)
  local torque = ok and stats.torque or data.ratedTorque

  -- Every check that can fail is done by now, so the car is never left half changed.
  local _, oldCoupling = prepareCoupling(vehicle, gearboxRow)
  local converter = mountKeysOf(oldCoupling)
  for key, value in pairs(data.torqueConverter) do converter[key] = value end
  converter.lockupClutchTorque = math.max(torque, data.ratedTorque) * data.lockupMargin
  vehicle[converterName] = converter

  local gearbox = mountKeysOf(vehicle.gearbox)
  for key, value in pairs(data.gearbox) do gearbox[key] = deepcopy(value) end
  gearbox.gearRatios = deepcopy(data.gearRatios)
  gearboxRow.type = "automaticGearbox"
  vehicle.gearbox = gearbox

  setController(controller, data)
  removeLeverControllers(vehicle)
end

return M
