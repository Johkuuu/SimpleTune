-- SimpleTune: makes the clutch or torque converter that came with another car's gearbox
-- work with this car's engine. A truck's converter would stall a small engine, and a small
-- car's clutch would burn behind a big one. The rules are simple ones made up by SimpleTune.

local M = {}

local enginePower = require("simpleTune/index/enginePower")

local rpmToAV = math.pi / 30
local usualInertia = 0.1 -- kg m2, the flywheel of a common car
local lockupReserve = 1.15 -- of the engine's torque, what the lock-up clutch has to hold
local usualClutchMass = 10 -- kg, what the game takes if a clutch says nothing
-- The revs a converter lets the engine reach with the car held still. Shares of the redline.
local lowestStall, highestStall = 0.28, 0.55
local lowestStallOverIdle = 1.6
-- From the game's torqueConverter.lua: torque = factor * stiffness / (1 + stiffness) * diameter^5 * speed^2
local converterFactor = 0.004 * 844
local usualDiameter, usualStiffness = 0.30, 10

local function getNumber(section, key)
  local value = type(section) == "table" and tonumber(section[key])
  return value and value == value and math.abs(value) ~= math.huge and value or nil
end

-- The flywheel's inertia is part of the clutch or converter, or of a dual-clutch gearbox.
-- Nil if the car says nothing about it.
function M.getInertia(vehicle, chain)
  return getNumber(vehicle[(chain.coupling or chain.gearbox).name], "additionalEngineInertia")
end

local function matchInertia(section, own)
  section.additionalEngineInertia = own or math.min(getNumber(section, "additionalEngineInertia") or usualInertia, usualInertia)
end

-- Nothing about its strength: the game then makes it strong enough for the engine.
local function matchClutch(clutch, stats)
  clutch.lockTorque = nil
  local neededMass = 2 + 0.006 * (stats.torque or 0) -- a light one overheats behind a strong engine
  clutch.clutchMass = math.max(getNumber(clutch, "clutchMass") or usualClutchMass, neededMass)
end

-- isLoosenOnly: a converter that lets the engine rev higher than needed is left as it is.
local function matchStall(converter, engine, redline, isLoosenOnly)
  local peaks = enginePower.getPeaks(engine)
  if not peaks or not redline or redline <= 0 then return end
  local stiffness = getNumber(converter, "converterStiffness") or usualStiffness
  local diameter = getNumber(converter, "converterDiameter") or usualDiameter
  local factor = converterFactor * stiffness / (1 + stiffness)
  if factor <= 0 or diameter <= 0 then return end
  local stall = math.sqrt(peaks.torque / (factor * diameter ^ 5)) / rpmToAV
  local highest = highestStall * redline
  local lowest = math.min(math.max(lowestStall * redline, lowestStallOverIdle * (getNumber(engine, "idleRPM") or 0)), highest)
  local wanted = math.max(stall, lowest)
  if not isLoosenOnly then wanted = math.min(wanted, highest) end
  if wanted ~= stall then converter.converterDiameter = (peaks.torque / (factor * (wanted * rpmToAV) ^ 2)) ^ 0.2 end
end

-- For the car's own converter behind a swapped engine: a truck's would hold a small engine
-- below its idle revs, so that it stalls. A smaller one also turns less mass, like in the
-- game's own converters: with the fifth power of its size.
-- Does nothing for a car without a converter.
function M.loosen(converter, engine, redline)
  if type(converter) ~= "table" then return end
  local own, inertia = getNumber(converter, "converterDiameter") or usualDiameter, getNumber(converter, "additionalEngineInertia")
  matchStall(converter, engine, redline, true)
  local new = getNumber(converter, "converterDiameter") or own
  if new < own and inertia then converter.additionalEngineInertia = inertia * (new / own) ^ 5 end
end

local function matchLockup(converter, donorSection, stats)
  if not stats.torque then return end
  local strongest = math.max(getNumber(converter, "lockupClutchTorque") or 0, getNumber(donorSection, "lockupClutchTorque") or 0)
  converter.lockupClutchTorque = math.max(strongest, stats.torque * lockupReserve)
end

-- inertia: from getInertia, before the gearbox was changed.
function M.apply(vehicle, donor, stats, inertia, keepsCoupling)
  if donor.coupling then
    vehicle.gearbox.additionalEngineInertia = nil
  else
    vehicle.gearbox.lockTorque = nil
    matchInertia(vehicle.gearbox, inertia)
  end
  if keepsCoupling or not donor.coupling then return end

  local name = donor.coupling.name
  local section = vehicle[name]
  matchInertia(section, inertia)
  if name == "clutch" then
    matchClutch(section, stats)
  else
    section.converterTorque = nil -- see matchClutch
    matchStall(section, vehicle.mainEngine, stats.redline)
    matchLockup(section, donor.sections[name], stats)
  end
end

return M
