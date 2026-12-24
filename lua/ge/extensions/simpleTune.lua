-- SimpleTune: GE Lua entry point.
-- Responsibility: lifecycle hooks and tracking the player's current vehicle.
-- Features belong in their own modules under simpleTune/.

local M = {}

M.dependencies = {"simpleTune_bridge", "simpleTune_swapper", "simpleTune_parts", "simpleTune_tuner", "simpleTune_physicsGuard",
  "simpleTune_ui_mainWindow"}

local logTag = "simpleTune"
local version = "1.2.0"
local noVehicle = -1 -- the ID the game uses for "no vehicle"
local walkerModel = "unicycle" -- what the player is in while walking

local activeVehicleId = noVehicle

local function describeVehicle(vehicleId)
  local vehicle = vehicleId ~= noVehicle and getObjectByID(vehicleId)
  if not vehicle then return "none" end
  return string.format("%s (id %d)", tostring(vehicle.JBeam), vehicleId)
end

-- The game's figure of a walking player is a vehicle too, but there is nothing to tune on it.
local function isWalker(vehicleId)
  local vehicle = vehicleId and vehicleId ~= noVehicle and getObjectByID(vehicleId)
  return vehicle and vehicle.JBeam == walkerModel
end

local function setActiveVehicle(vehicleId)
  activeVehicleId = not isWalker(vehicleId) and vehicleId or noVehicle
  log("I", logTag, "Active vehicle: " .. describeVehicle(activeVehicleId))
  simpleTune_bridge.attach(activeVehicleId ~= noVehicle and activeVehicleId or nil)
end

local function onExtensionLoaded()
  log("I", logTag, "SimpleTune " .. version .. " loaded")
  -- After a Lua reload (Ctrl+L) the player may already be in a vehicle,
  -- and no switch event is sent for it.
  setActiveVehicle(be and be:getPlayerVehicleID(0))
end

local function onExtensionUnloaded()
  -- Without the mod nobody reads the car's live values. The bridge does the same when it
  -- is unloaded itself, which can be before or after this module.
  if simpleTune_bridge then simpleTune_bridge.stopLive() end
  log("I", logTag, "SimpleTune unloaded")
end

local function onVehicleSwitched(_, newVehicleId, player)
  if player ~= 0 then return end -- only follow the first player
  setActiveVehicle(newVehicleId)
end

M.version = version

M.onExtensionLoaded = onExtensionLoaded
M.onExtensionUnloaded = onExtensionUnloaded
M.onVehicleSwitched = onVehicleSwitched

return M
