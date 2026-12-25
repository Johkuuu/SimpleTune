-- SimpleTune (vehicle side): how a turbo and a straight pipe affect each other.
-- Responsibility: the turbo's spool-up and whistle with a straight pipe, and how much
-- the turbo quiets the exhaust.
--
-- A turbine is driven by the pressure drop across it. With less pressure behind it the
-- same gas does more work: with typical pressures (250 kPa in front, 125 kPa behind a
-- stock exhaust, 108 kPa behind an open pipe) about 19 % more at full flow, and less
-- at the low flow where a turbo spools up. The wastegate still holds the same boost,
-- so the turbo comes in earlier and peak boost stays.
-- The turbine's whistle leaves through the pipe, and no muffler takes it away any more.
-- It is made much louder than that alone, so that it is heard over the open exhaust.
-- It is loudest under load. Without throttle little gas drives the turbine, and it fades.
-- A small turbine sits tight in the gas stream and smooths the pulses more than a big one.

local M = {}

local upvalues = require("simpleTune/upvalues")

local spoolGain = 0.12 -- more drive for the turbine when all back pressure is gone
local whineGain = 2 -- louder turbine whistle: 1 + this times the game's volume
local lowSpeedShare = 0.5 -- 0 = volume grows evenly with the turbo's speed like in the game, 1 = with its square root
local coastingWhine = 0.4 -- share of the whistle's volume without load
local rpmToAV = math.pi / 30
local smallInertia, bigInertia = 0.08, 0.8 -- the game's "inertia" of small and big turbos

local engine
local turbo      -- the game's turbo module, nil if none is fitted
local driveCurve -- engine RPM -> how hard the exhaust drives the turbine; the game's own table
local stockDrive -- the same values as the car came with
local driveFactor = 1
local whine      -- {source, volumePerAV, pitchPerAV, boostSpeed}: the whistle's sound and how the game sets it
local stockUpdateSounds -- the game's own function once ours is in its place, which is done only once
local isLoud = false
local hasWhineFailed = false -- the louder whistle raised an error; off until the car is reset
local size = 0.5 -- 0 = small turbo, 1 = big

local function readSize(device)
  local name = (v.data[device.name] or {}).turbocharger
  local inertia = name and v.data[name] and tonumber(v.data[name].inertia)
  if not inertia or inertia <= 0 then return 0.5 end
  local share = (math.log(inertia) - math.log(smallInertia)) / (math.log(bigInertia) - math.log(smallInertia))
  return math.min(math.max(share, 0), 1)
end

-- How fast the turbo turns when it makes its full boost, in rad/s. Its pressure table often goes
-- on far beyond that. Nil if the game's data is not as expected.
local function getBoostSpeed(data)
  local points = type(data) == "table" and type(data.pressurePSI) == "table" and data.pressurePSI or {}
  local boost = electrics.values.turboBoostMax or 0
  local lastRPM, lastPSI
  for _, point in ipairs(points) do
    local rpm, psi = tonumber(point[1]), tonumber(point[2])
    if not rpm or not psi then return nil end
    if lastPSI and psi > lastPSI and psi >= boost then
      rpm = lastRPM + (rpm - lastRPM) * math.max(boost - lastPSI, 0) / (psi - lastPSI)
      return rpm > 0 and rpm * rpmToAV or nil
    end
    lastRPM, lastPSI = rpm, psi
  end
  return lastRPM and lastRPM > 0 and lastRPM * rpmToAV or nil
end

-- Called again for the same turbo it keeps what it has read, as the turbine's drive can be tuned by then.
function M.init(device)
  if turbo and turbo == device.turbocharger then return end
  turbo = nil
  if not device.turbocharger or device.turbocharger.isExisting ~= true then return end
  engine, turbo = device, device.turbocharger
  size = readSize(device)
  -- The game keeps these to itself. If an update renames them, that effect is left out.
  local data = upvalues.find(turbo.updateFixedStep, "turbo")
  driveCurve = type(data) == "table" and type(data.turboExhaustCurve) == "table" and data.turboExhaustCurve or nil
  stockDrive, driveFactor, hasWhineFailed = {}, 1, false
  local update = turbo.updateSounds
  local source = upvalues.find(update, "turboWhineLoop")
  local volume, pitch = upvalues.find(update, "turboWhineVolumePerAV"), upvalues.find(update, "turboWhinePitchPerAV")
  whine = source and type(volume) == "number" and type(pitch) == "number" and {source = source, volumePerAV = volume, pitchPerAV = pitch} or nil
  if whine then whine.boostSpeed = getBoostSpeed(data) end
end

-- The curve can grow when the rev limit is raised (see boost.lua), so new values are
-- taken as stock when they first show up.
local function setDrive(factor)
  if not driveCurve then return end
  for rpm, value in pairs(driveCurve) do
    if type(value) == "number" then
      stockDrive[rpm] = stockDrive[rpm] or value / driveFactor
      driveCurve[rpm] = stockDrive[rpm] * factor
    end
  end
  driveFactor = factor
end

-- The speed that sets the whistle's volume. Below full boost it is a bit higher than the real
-- one, so that the spool-up is heard early. From full boost on it is the same.
local function getLoudSpeed(speed)
  if not whine.boostSpeed or speed <= 0 or speed >= whine.boostSpeed then return speed end
  return speed + (math.sqrt(speed * whine.boostSpeed) - speed) * lowSpeedShare
end

local function setLouderWhine()
  local speed = turbo.turboAV or 0
  local load = engine.soundLoadSmoother and math.min(math.max(engine.soundLoadSmoother:value(), 0), 1) or 1
  local gain = (1 + whineGain) * (coastingWhine + (1 - coastingWhine) * load)
  obj:setVolumePitch(whine.source, getLoudSpeed(speed) * whine.volumePerAV * gain, speed * whine.pitchPerAV)
end

-- The engine calls turbo.updateSounds every frame (combustionEngine.lua), and the game sets the
-- whistle's volume in it. The louder one is set right after it. An error here would stop the
-- whole car, so the louder whistle is switched off if it fails.
-- This function stays in place from then on, also while nothing is louder: another mod can have
-- wrapped it, and putting it in a second time would make the two call each other without end.
local function updateSounds(...)
  stockUpdateSounds(...)
  if not isLoud then return end
  local ok, err = pcall(setLouderWhine)
  if ok then return end
  isLoud, hasWhineFailed = false, true
  log("W", "simpleTune", "The louder turbo whistle is switched off for this vehicle: " .. tostring(err))
end

local function setWhine(isLouder)
  isLoud = whine ~= nil and isLouder and not hasWhineFailed
  if isLoud and not stockUpdateSounds then stockUpdateSounds, turbo.updateSounds = turbo.updateSounds, updateSounds end
end

function M.isFitted() return turbo ~= nil end

-- 0 = small turbo, 1 = big.
function M.getSize() return size end

-- relief: 0 to 1, how much back pressure is gone (see exhaustFlow.lua)
function M.apply(isStraight, relief)
  if not turbo then return end
  setDrive(isStraight and 1 + spoolGain * relief or 1)
  setWhine(isStraight)
end

-- Puts the game's whistle and the turbine's drive back, the whistle first as it can't fail.
-- For tuning.lua, when the exhaust modules are switched off after an error.
function M.cleanup()
  if not turbo then return end
  setWhine(false)
  setDrive(1)
end

-- A vehicle reset gives a whistle that failed a new try, the next time the settings are applied.
function M.onReset()
  hasWhineFailed = false
end

return M
