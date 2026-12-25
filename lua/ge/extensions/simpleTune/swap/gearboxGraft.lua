-- SimpleTune: puts a gearbox from another car in the place of the car's own one.
-- Everything behind the gearbox (shafts, transfer case, differentials) stays the car's. So
-- does its clutch or torque converter, as long as the new gearbox takes the same kind.

local M = {}

local couplingMatch = require("simpleTune/swap/couplingMatch")
local drivetrainMatch = require("simpleTune/swap/drivetrainMatch")
local gearboxChain = require("simpleTune/swap/gearboxChain")
local shiftMatch = require("simpleTune/swap/shiftMatch")

local logTag = "simpleTune"

-- What ties a device to the car's own nodes and beams.
local mountKeys = {breakTriggerBeam = true, visualPositionRelativeParent = true}
local function isMountKey(key)
  if type(key) ~= "string" then return false end
  return mountKeys[key] or key:find(":$") ~= nil or key:find("_nodes$") ~= nil or key:find("^deformGroup") ~= nil
end

-- Row keys that say how a device works, the rest says which part of the car it belongs to.
local deviceKeys = {type = true, name = true, inputName = true, inputIndex = true, uiName = true}

-- What a gear lever model moves with. It logs an error for any other type of gearbox.
local leverTypes = {["propAnimation/hPattern"] = "manualGearbox", ["propAnimation/sequentialLever"] = "sequentialGearbox"}

local function newDevice(own, donor)
  local device = {}
  for key, value in pairs(own) do
    if deviceKeys[key] or isMountKey(key) or key == "partOrigin" or key == "partPath" then device[key] = value end
  end
  for key in pairs(deviceKeys) do device[key] = donor[key] end
  return device
end

local function newSection(own, donor)
  local section = {}
  for key, value in pairs(donor or {}) do
    if not isMountKey(key) then section[key] = deepcopy(value) end
  end
  for key, value in pairs(own or {}) do
    if isMountKey(key) then section[key] = value end
  end
  return section
end

local function getFreeKey(devices)
  local highest = 0
  for key in pairs(devices) do
    if type(key) == "number" then highest = math.max(highest, key) end
  end
  return highest + 1
end

-- Something else, for example a pump, can hang on the clutch or converter that goes.
local function checkCoupling(devices, chain)
  if not chain.coupling then return end
  for _, device in pairs(devices) do
    if type(device) == "table" and device.inputName == chain.coupling.name and device ~= chain.gearbox then
      error("the car's " .. tostring(device.name) .. " also hangs on its " .. chain.coupling.name)
    end
  end
end

local function removeLevers(vehicle, gearboxType)
  for key, controller in pairs(type(vehicle.controller) == "table" and vehicle.controller or {}) do
    local wanted = type(controller) == "table" and leverTypes[controller.fileName]
    if wanted and wanted ~= gearboxType then vehicle.controller[key] = nil end
  end
end

-- donor: see gearboxDonor.lua. Raises an error, with the car untouched, if it can't be fitted.
-- stats: what the car's engine makes now, see engineStats.lua.
function M.apply(vehicle, donor, stats)
  local devices = vehicle.powertrain
  local chain = gearboxChain.find(devices)
  local own, new = chain.coupling, donor.coupling
  local keepsCoupling = (own and own.type) == (new and new.type)
  if not keepsCoupling then checkCoupling(devices, chain) end

  -- From here on nothing is expected to fail any more.
  local inertia = couplingMatch.getInertia(vehicle, chain)
  devices[chain.gearboxKey] = newDevice(chain.gearbox, donor.gearbox)
  vehicle.gearbox = newSection(vehicle.gearbox, donor.sections.gearbox)
  if not keepsCoupling then
    local ownSection = own and vehicle[own.name]
    if own then
      devices[chain.couplingKey] = nil
      vehicle[own.name] = nil
    end
    if new then
      devices[chain.couplingKey or getFreeKey(devices)] = newDevice(own or chain.gearbox, new)
      vehicle[new.name] = newSection(ownSection, donor.sections[new.name])
    end
  end
  removeLevers(vehicle, donor.gearbox.type)

  -- The gearbox is in, so a problem below is only worth a warning, and the steps don't
  -- depend on each other.
  local ok, err = pcall(couplingMatch.apply, vehicle, donor, stats, inertia, keepsCoupling)
  if not ok then log("W", logTag, "Could not match the clutch or torque converter to the engine: " .. tostring(err)) end
  if donor.gearbox.type == "dctGearbox" then
    ok, err = pcall(drivetrainMatch.limitOvershoot, vehicle.mainEngine, stats.redline)
    if not ok then log("W", logTag, "Could not match the rev limiter to the gearbox: " .. tostring(err)) end
  end
  ok, err = pcall(shiftMatch.apply, vehicle, donor, stats, keepsCoupling, chain.gearbox.type)
  if not ok then log("W", logTag, "Could not match the shift points to the engine: " .. tostring(err)) end
end

return M
