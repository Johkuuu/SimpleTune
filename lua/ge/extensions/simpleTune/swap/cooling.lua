-- SimpleTune: gives a swapped engine a radiator that can keep it cool.
-- The car keeps its own radiator data, upgraded if the new engine needs more.

local M = {}

local engineStats = require("simpleTune/swap/engineStats")

-- Radiator area x effectiveness needed per kW. Stock cars have 13-17, race radiators 25 or more.
local coolingPerKW = 25
local minFanAirSpeed = 4 -- for a strong engine at low speed

local radiatorKeys = {
  "radiatorArea", "radiatorEffectiveness", "coolantVolume", "thermostatTemperature",
  "radiatorFanType", "radiatorFanTemperature", "radiatorFanMaxAirSpeed", "radiatorFanLoopEvent",
  "radiatorFanVolume", "oilRadiatorArea", "oilRadiatorEffectiveness", "oilThermostatTemperature"
}

-- For a water-cooled engine in a car that never had a radiator
local defaultRadiator = {
  radiatorArea = 0.35, radiatorEffectiveness = 10000, coolantVolume = 10, thermostatTemperature = 90,
  radiatorFanType = "electric", radiatorFanTemperature = 100, radiatorFanMaxAirSpeed = 3
}

local function getCoolingPower(engine)
  return (tonumber(engine.radiatorArea) or 0) * (tonumber(engine.radiatorEffectiveness) or 0)
end

local function chooseRadiator(engine, hostEngine)
  if getCoolingPower(engine) > getCoolingPower(hostEngine) then return engine end
  return getCoolingPower(hostEngine) > 0 and hostEngine or defaultRadiator
end

-- vehicle already has the new engine, hostEngine is the one it replaced.
function M.apply(vehicle, hostEngine)
  local engine = vehicle.mainEngine
  if engine.isAirCooledOnly then return end

  local radiator = chooseRadiator(engine, hostEngine)
  for _, key in ipairs(radiatorKeys) do
    engine[key] = radiator[key]
  end
  engine.radiator = engine.radiator or {} -- the game requires it as soon as there is a radiator

  local needed = (engineStats.measure(vehicle).powerKW or 0) * coolingPerKW
  if getCoolingPower(engine) < needed then
    engine.radiatorEffectiveness = needed / engine.radiatorArea
    engine.radiatorFanMaxAirSpeed = math.max(tonumber(engine.radiatorFanMaxAirSpeed) or 0, minFanAirSpeed)
  end
end

return M
