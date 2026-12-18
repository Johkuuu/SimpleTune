-- SimpleTune: GE Lua entry point.
-- Responsibility: lifecycle hooks and tracking the player's current vehicle.
-- Features belong in their own modules under simpleTune/.

local M = {}

M.dependencies = {"simpleTune_bridge", "simpleTune_swapper", "simpleTune_parts", "simpleTune_tuner", "simpleTune_ui_mainWindow"}

local logTag = "simpleTune"
local version = "0.18.0"
local noVehicle = -1 -- the ID the game uses for "no vehicle"

local activeVehicleId = noVehicle

local function describeVehicle(vehicleId)
  local vehicle = vehicleId ~= noVehicle and getObjectByID(vehicleId)
  if not vehicle then return "none" end
  return string.format("%s (id %d)", tostring(vehicle.JBeam), vehicleId)
end

local function setActiveVehicle(vehicleId)
  activeVehicleId = vehicleId or noVehicle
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
  log("I", logTag, "SimpleTune unloaded")
end

local function onVehicleSwitched(_, newVehicleId, player)
  if player ~= 0 then return end -- only follow the first player
  setActiveVehicle(newVehicleId)
end

local function getActiveVehicleId()
  return activeVehicleId ~= noVehicle and activeVehicleId or nil
end

M.version = version

M.onExtensionLoaded = onExtensionLoaded
M.onExtensionUnloaded = onExtensionUnloaded
M.onVehicleSwitched = onVehicleSwitched

M.getActiveVehicleId = getActiveVehicleId

return M
