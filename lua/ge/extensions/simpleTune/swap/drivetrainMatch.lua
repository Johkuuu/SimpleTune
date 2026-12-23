-- SimpleTune: adjusts the parts around a swapped engine so that it can be driven.
-- Covers fuel type, shift points, rev limiter overshoot, a torque converter too big for the
-- engine, and the torque that clutches, torque converters, lock-up clutches and dual-clutch
-- gearboxes can hold. The torque is matched on its own, once everything that adds torque is
-- fitted: a turbo or supercharger kit counts as well.

local M = {}

local couplingMatch = require("simpleTune/swap/couplingMatch")
local engineStats = require("simpleTune/swap/engineStats")

local logTag = "simpleTune"
local idleMargin = 1.15   -- never shift down or launch closer to idle than this
local maxOvershoot = 0.04 -- of the redline, for soft rev limiters

local controllerRPMKeys = {
  "lowShiftDownRPM", "highShiftDownRPM", "lowShiftUpRPM", "highShiftUpRPM",
  "clutchLaunchStartRPM", "clutchLaunchTargetRPM", "torqueConverterLockupRPM",
  "cvtLowRPM", "cvtHighRPM"
}
local clutchRPMKeys = {"engageRPMStart", "engageRPMEnd"}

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

local function convertTanks(vehicle)
  local engine = vehicle.mainEngine
  local names = type(engine.energyStorage) == "table" and engine.energyStorage or {engine.energyStorage}
  for _, tank in pairs(vehicle.energyStorage or {}) do
    if type(tank) == "table" and tank.type == "fuelTank" and tableContains(names, tank.name) then
      vehicle[tank.name] = vehicle[tank.name] or {}
      fillTank(vehicle[tank.name], engine.requiredEnergyType or "gasoline")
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
  scaleRPM(vehicle.vehicleController, controllerRPMKeys, factor, minRPM)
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

-- Lets the clutch, the torque converter and its lock-up clutch hold what the car makes now.
-- before holds the engineStats of the car as it came, with its own engine and without kits.
-- Call it once, after the engine swap and the kits: called twice it would count the same
-- gain twice. Nothing else is touched, so it also fits a car that only got a kit.
function M.applyTorque(vehicle, before)
  matchTorque(vehicle, before, engineStats.measure(vehicle))
end

return M
