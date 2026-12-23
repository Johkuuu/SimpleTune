-- SimpleTune: replaces the car's engine data with a donor engine.
-- Everything tied to the car's own body (nodes, damage groups, tanks) is kept.

local M = {}

-- Engine keys that describe how the engine is mounted in this car.
local mountKeys = {
  energyStorage = true,
  nitrousOxideInjection = true, -- the bottle is part of the car
  nitrousOxideLuaFileName = true,
  breakTriggerBeam = true,
  waterDamage = true,
  engineBlock = true,
  radiator = true,
  numberOfOutputPorts = true,
  electricsThrottleName = true, -- set by a separate controller, e.g. a governor
  electricsThrottleFactorName = true
}

local leastLossScale, mostLossScale = 0.25, 1.5

local linkedSectionNames = {
  turbocharger = "simpleTuneTurbocharger",
  supercharger = "simpleTuneSupercharger",
  soundConfig = "simpleTuneSoundConfig",
  soundConfigExhaust = "simpleTuneSoundConfigExhaust"
}

local function isMountKey(key)
  return mountKeys[key]
    or key:find(":", 1, true) ~= nil -- unresolved node links
    or key:find("_nodes$") ~= nil    -- resolved node links
    or key:find("^deformGroups") ~= nil
end

-- engine.torque is a list of {rpm, Nm} rows under a header row.
local function peakTorque(engine)
  local peak = 0
  for _, row in ipairs(type(engine.torque) == "table" and engine.torque or {}) do
    local torque = type(row) == "table" and tonumber(row[2])
    if torque then peak = math.max(peak, torque) end
  end
  return peak
end

-- The torque an exhaust costs grows with the gas pushed through it, so the car's loss
-- table (rows of {rpm, Nm}) is scaled to the new engine's size, within limits.
local function scaledLoss(loss, hostPeak, newPeak)
  if type(loss) ~= "table" or hostPeak <= 0 or newPeak <= 0 then return loss end
  local ratio = math.max(leastLossScale, math.min(newPeak / hostPeak, mostLossScale))
  local scaled = {}
  for i, row in ipairs(loss) do
    local rpm, torque = type(row) == "table" and tonumber(row[1]), type(row) == "table" and tonumber(row[2])
    scaled[i] = rpm and torque and {rpm, torque * ratio} or deepcopy(row)
  end
  return scaled
end

-- vehicle is the game's vehicle data while it is being assembled.
function M.apply(vehicle, donor)
  local hostEngine = vehicle.mainEngine
  local newEngine = {}

  for key, value in pairs(donor.engine) do
    if type(key) == "string" and not isMountKey(key) then newEngine[key] = deepcopy(value) end
  end
  for key, value in pairs(hostEngine) do
    if type(key) == "string" and isMountKey(key) then newEngine[key] = value end
  end

  -- An engine that brings no exhaust of its own breathes through the car's.
  if newEngine.torqueModExhaust == nil then
    newEngine.torqueModExhaust = scaledLoss(hostEngine.torqueModExhaust, peakTorque(hostEngine), peakTorque(newEngine))
  end

  -- A new name for each section, so nothing is mixed with the car's old turbo or sounds.
  for key, sectionName in pairs(linkedSectionNames) do
    local section = donor.sections[key]
    vehicle[sectionName] = section and deepcopy(section) or nil
    newEngine[key] = section and sectionName or nil
  end

  vehicle.mainEngine = newEngine
end

return M
