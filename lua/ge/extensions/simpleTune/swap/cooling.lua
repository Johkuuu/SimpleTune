-- SimpleTune: gives a swapped engine, or one with a turbo or supercharger kit, a radiator that
-- can keep it cool. The car keeps its own radiator data, upgraded if the new engine needs more.
-- Water and oil cooling are chosen separately, each from the engine that has more of it.

local M = {}

local engineStats = require("simpleTune/swap/engineStats")

-- Radiator area x effectiveness needed per kW. Stock cars have 13-17, race radiators 25 or more.
local coolingPerKW = 25
local minFanAirSpeed = 4 -- for a strong engine at low speed

local radiatorKeys = {
  "radiatorArea", "radiatorEffectiveness", "coolantVolume", "thermostatTemperature",
  "radiatorFanType", "radiatorFanTemperature", "radiatorFanMaxAirSpeed", "radiatorFanLoopEvent",
  "radiatorFanVolume"
}
local oilCoolerKeys = {"oilRadiatorArea", "oilRadiatorEffectiveness", "oilThermostatTemperature"}

-- For a water-cooled engine in a car that never had a radiator
local defaultRadiator = {
  radiatorArea = 0.35, radiatorEffectiveness = 10000, coolantVolume = 10, thermostatTemperature = 90,
  radiatorFanType = "electric", radiatorFanTemperature = 100, radiatorFanMaxAirSpeed = 3
}

local function getCoolingPower(engine)
  return (tonumber(engine.radiatorArea) or 0) * (tonumber(engine.radiatorEffectiveness) or 0)
end

local function getOilCoolingPower(engine)
  return (tonumber(engine.oilRadiatorArea) or 0) * (tonumber(engine.oilRadiatorEffectiveness) or 0)
end

local function chooseRadiator(engine, hostEngine)
  if getCoolingPower(engine) > getCoolingPower(hostEngine) then return engine end
  return getCoolingPower(hostEngine) > 0 and hostEngine or defaultRadiator
end

local function copyKeys(engine, source, keys)
  for _, key in ipairs(keys) do
    engine[key] = source[key]
  end
end

-- vehicle already has the new engine, hostEngine is the one it replaced.
function M.apply(vehicle, hostEngine)
  local engine = vehicle.mainEngine
  if engine.isAirCooledOnly then return end

  copyKeys(engine, chooseRadiator(engine, hostEngine), radiatorKeys)
  -- The better radiator can belong to an engine without an oil cooler, so the car's own oil
  -- cooler stays unless the new engine brings a bigger one.
  if getOilCoolingPower(hostEngine) > getOilCoolingPower(engine) then copyKeys(engine, hostEngine, oilCoolerKeys) end
  engine.radiator = engine.radiator or {} -- the game requires it as soon as there is a radiator
end

-- Makes the radiator good enough for the power the engine makes with everything that was fitted.
-- An engine without a radiator is left as it is.
function M.matchPower(vehicle)
  local engine = vehicle.mainEngine
  local own = getCoolingPower(engine)
  if engine.isAirCooledOnly or own <= 0 then return end
  local needed = (engineStats.measure(vehicle).powerKW or 0) * coolingPerKW
  if own < needed then
    engine.radiatorEffectiveness = needed / engine.radiatorArea
    engine.radiatorFanMaxAirSpeed = math.max(tonumber(engine.radiatorFanMaxAirSpeed) or 0, minFanAirSpeed)
  end
end

return M
