-- SimpleTune: adjusts the parts around a swapped engine so that it can be driven.
-- Covers fuel type, shift points, rev limiter overshoot, a torque converter too big for the
-- engine, and the torque that clutches, torque converters, lock-up clutches and dual-clutch
-- gearboxes can hold. The torque is matched on its own, once everything that adds torque is
-- fitted: a turbo or supercharger kit counts as well.

local M = {}

local couplingMatch = require("simpleTune/swap/couplingMatch")
local engineStats = require("simpleTune/swap/engineStats")
local shiftMatch = require("simpleTune/swap/shiftMatch")

local logTag = "simpleTune"
local idleMargin = 1.15   -- never shift down or launch closer to idle than this
local maxOvershoot = 0.04 -- of the redline, for soft rev limiters

local controllerRPMKeys = {
  "lowShiftDownRPM", "highShiftDownRPM", "lowShiftUpRPM", "highShiftUpRPM",
  "clutchLaunchStartRPM", "clutchLaunchTargetRPM", "torqueConverterLockupRPM",
  "cvtLowRPM", "cvtHighRPM"
}
local clutchRPMKeys = {"engageRPMStart", "engageRPMEnd"}

-- What the game takes for a car that says nothing, and the most it can be: a share of the
-- redline. A truck engine would never reach the game's values.
local defaultRPMs = {
  lowShiftDownRPM = {2000, 0.31}, highShiftDownRPM = {3500, 0.54}, lowShiftUpRPM = {2500, 0.42}, highShiftUpRPM = {5000, 0.77},
  clutchLaunchStartRPM = {2000, 0.31}, clutchLaunchTargetRPM = {3000, 0.46}
}

local function scaleRPM(section, keys, factor, minRPM)
  if type(section) ~= "table" then return end
  local function scale(rpm)
    if type(rpm) ~= "number" or rpm <= 0 then return rpm end -- 0 means "never shift"
    return math.max(rpm * factor, minRPM)
  end
  for _, key in ipairs(keys) do
    local value = section[key]
    if type(value) == "table" then
      for i, rpm in pairs(value) do value[i] = scale(rpm) end
    else
      section[key] = scale(value)
    end
  end
end

local function strengthen(section, key, factor)
  if type(section) == "table" and tonumber(section[key]) then section[key] = section[key] * factor end
end

-- The game knows how much energy is in these. For any other fuel, which only mods use, the
-- tank has to say it itself, or it counts as empty.
local gameFuels = {gasoline = true, diesel = true, kerosene = true}
local otherFuels = { -- energyDensity in J/kg, liquidDensity in kg/L
  methanol = {energyDensity = 19900000, liquidDensity = 0.79},
  ethanol = {energyDensity = 26800000, liquidDensity = 0.79}
}
local unknownFuel = {energyDensity = 41500000, liquidDensity = 0.75} -- treated like gasoline

local function fillTank(tank, fuel)
  if (tank.energyType or "gasoline") == fuel then return end
  local values = not gameFuels[fuel] and (otherFuels[fuel] or unknownFuel) or {}
  tank.energyType = fuel
  tank.energyDensity, tank.fuelLiquidDensity = values.energyDensity, values.liquidDensity
end

local function usesTank(engine, tankName)
  local storage = engine.energyStorage
  return storage == tankName or type(storage) == "table" and tableContains(storage, tankName)
end

-- A second engine that runs from the same tank has to take the new fuel too, or it would
-- find nothing in there it can burn.
local function convertOtherEngines(vehicle, tankName, fuel)
  for _, device in pairs(vehicle.powertrain or {}) do
    local engine = type(device) == "table" and device.type == "combustionEngine" and vehicle[device.name]
    if type(engine) == "table" and usesTank(engine, tankName) then engine.requiredEnergyType = fuel end
  end
end

local function convertTanks(vehicle)
  local fuel = vehicle.mainEngine.requiredEnergyType or "gasoline"
  for _, tank in pairs(vehicle.energyStorage or {}) do
    if type(tank) == "table" and tank.type == "fuelTank" and usesTank(vehicle.mainEngine, tank.name) then
      vehicle[tank.name] = vehicle[tank.name] or {}
      fillTank(vehicle[tank.name], fuel)
      convertOtherEngines(vehicle, tank.name, fuel)
    end
  end
end

-- Dual-clutch gearboxes open the clutch 5% above the redline and then can't shift up.
-- Truck engines with a soft rev limiter would go past that and get stuck in first gear.
function M.limitOvershoot(engine, redline)
  if engine.revLimiterType ~= "soft" or not redline then return end
  local overshoot = tonumber(engine.revLimiterSmoothOvershootRPM)
  if overshoot then engine.revLimiterSmoothOvershootRPM = math.min(overshoot, redline * maxOvershoot) end
end

local function matchRevs(vehicle, engine, before, after)
  if not (before.redline and after.redline and before.redline > 0) then return end
  local factor = after.redline / before.redline
  local minRPM = (tonumber(engine.idleRPM) or 0) * idleMargin
  vehicle.vehicleController = vehicle.vehicleController or {}
  scaleRPM(vehicle.vehicleController, controllerRPMKeys, factor, minRPM)
  shiftMatch.scaleMap(vehicle.vehicleController, factor, minRPM)
  scaleRPM(vehicle.clutch, clutchRPMKeys, factor, minRPM)
end

local function matchTorque(vehicle, before, after)
  if not (before.torque and after.torque and after.torque > before.torque) then return end
  local factor = after.torque / before.torque
  strengthen(vehicle.torqueConverter, "lockupClutchTorque", factor)
  strengthen(vehicle.torqueConverter, "converterTorque", factor)
  strengthen(vehicle.clutch, "lockTorque", factor)
  strengthen(vehicle.gearbox, "lockTorque", factor) -- only a dual-clutch gearbox has one
end

-- before holds the engineStats of the car's old engine. The steps don't depend on
-- each other, so one that fails is logged and the others still run.
-- The clutch strength is not part of this, see applyTorque.
function M.apply(vehicle, before)
  local after = engineStats.measure(vehicle)
  local engine = vehicle.mainEngine
  local steps = {
    {"shift points", function() matchRevs(vehicle, engine, before, after) end},
    {"rev limiter", function() M.limitOvershoot(engine, after.redline) end},
    {"torque converter", function() couplingMatch.loosen(vehicle.torqueConverter, engine, after.redline) end},
    {"fuel type", function() convertTanks(vehicle) end}
  }
  for _, step in ipairs(steps) do
    local ok, err = pcall(step[2])
    if not ok then log("W", logTag, string.format("Could not match the %s to the engine: %s", step[1], tostring(err))) end
  end
end

-- Lowers what the game takes for a car that says nothing, for an engine that revs lower. Call it
-- last: a swapped gearbox would take these values for shift points the engine asks for.
function M.lowerDefaults(vehicle)
  local redline = engineStats.measure(vehicle).redline
  if not redline then return end
  local minRPM = (tonumber(vehicle.mainEngine.idleRPM) or 0) * idleMargin
  vehicle.vehicleController = vehicle.vehicleController or {}
  for key, default in pairs(defaultRPMs) do
    local highest = math.max(default[2] * redline, minRPM)
    if vehicle.vehicleController[key] == nil and highest < default[1] then vehicle.vehicleController[key] = highest end
  end
end

-- Lets the clutch, the torque converter and its lock-up clutch hold what the car makes now.
-- before holds the engineStats of the car as it came, with its own engine and without kits.
-- Call it once, after the engine swap and the kits: called twice it would count the same
-- gain twice. Nothing else is touched, so it also fits a car that only got a kit.
function M.applyTorque(vehicle, before)
  matchTorque(vehicle, before, engineStats.measure(vehicle))
end

return M
