-- SimpleTune (vehicle side): the tone of a straight pipe while driving.
-- Responsibility: work out the tone controls and the loudness of the open pipe from the
-- engine's revs, load and exhaust heat. exhaustSound.lua sends them to the game.
--
-- The curves are measurements on real engines (links in the README), turned into the game's controls:
--   [1] a 1.5 l four cylinder petrol engine with an open pipe and with its silencers, heard
--       0.5 m from the tip:
--       * the silencers take about 8 dB away at 1000 RPM and 8.3 dB more for every tenfold revs,
--         so an open pipe gains the most at high revs
--       * they take about 8 dB more from the high tones than from the whole. The open pipe's
--         share of high tones is steady up to 2000 RPM and grows by 16.5 dB per tenfold revs above
--       * from 60 % load up the loudness hardly changes
--   [2] a four cylinder car's exhaust: the pipe is closed at the valves and open at the tip, so it
--       booms where 1, 3, 5... quarter waves fit in it. From low to high revs its gas is 400 to
--       700 C at the engine and 200 to 400 C at the tip: on average 300 to 550 C
-- What is not measured: the game's own silencers are 4 to 6 dB quieter than an open pipe where
-- [1] found 10 to 13 dB, so every amount is taken at 0.45 of the real one. The measured engine's
-- rev limit is taken as 5500 RPM and every engine's revs are scaled to it. The share of the
-- rasp without load, the drop when coasting, the pulses, the size of the boom and how much a cold
-- pipe cools the gas are estimates.

local M = {}

local gameScale = 0.45 -- dB in the game for one dB measured
local measuredLimit, lowestRevs = 5500, 500 -- RPM of the engine in [1]
local silencerLoss, lossPerTenfold = 8, 8.3 -- dB at 1000 RPM, and more for every tenfold revs
local highLoss, highPerTenfold, highFrom = 8, 16.5, 2000 -- dB more for the high tones, growing from this RPM on
local unloadedRasp = 0.3 -- share of the rasp that is left without load
local loadRise = 1 -- dB quieter at light load than at full load
local coastDrop, coastLoad = 1.5, 0.3 -- dB quieter still with the throttle shut, fading in below this load
local coastRevs = 0.15 -- of the rev range above idle: from here on up an engine without load is coasting, not idling
local idleLoad = 0.25 -- the load an engine has when it only turns itself

local pipeDetour = 1.2 -- a pipe is longer than the straight line from engine to tip
local shortestPipe, longestPipe = 1, 6 -- meters
local idleHeat, limitHeat = 300, 550 -- degrees C, the gas's average heat in the pipe at idle and at the rev limit
local cruiseShare = 0.2 -- of the rev range: where an engine spends most of its time
local booms = {{gain = 5, width = 0.3}, {gain = 3, width = 0.3}} -- dB, the pipe's two tones nearest to cruising revs
local pulseBoomWidth = 0.35 -- octaves around a tone of the pipe in which the firing pulses boom, see getPulseBoom
local highestGain = 12 -- dB, no tone control ends up higher than this

-- bass in dB on top of the engine's own tone, rasp as a share of the measured petrol engine's
local tones = {gasoline = {bass = 2.5, rasp = 1}, diesel = {bass = 3, rasp = 0.25}}

local engine
local stock      -- the tone settings the engine came with
local fuel       -- its row of the table above
local raspShare = 1
local firingPerRPM = 0.05 -- firing pulses per second for every RPM
local pipeLength -- meters, nil without a modelled pipe
local slots = {} -- the free tone controls, each {freq, gain, reso: the game's names}
local firstTone  -- quarter waves of the lowest tone of the pipe that booms, nil without a modelled pipe
local tone = {}  -- what getTone returns, reused every frame

local function clamp01(value) return math.min(math.max(value, 0), 1) end

-- turboRasp: how much of the rasp a turbine lets through, 1 without a turbo
function M.init(device, params, turboRasp)
  engine, raspShare = device, turboRasp
  fuel = tones[device.requiredEnergyType] or tones.gasoline
  firingPerRPM = params.fundamentalFrequencyRPMCoef or 0.05
  stock = {eq_a_gain = params.eq_a_gain, eq_b_gain = params.eq_b_gain, eq_e_gain = params.eq_e_gain}
  slots, pipeLength, firstTone = {}, nil, nil
  for _, letter in ipairs({"c", "d"}) do
    local slot = {freq = "eq_" .. letter .. "_freq", gain = "eq_" .. letter .. "_gain", reso = "eq_" .. letter .. "_reso"}
    stock[slot.freq], stock[slot.gain], stock[slot.reso] = params[slot.freq], params[slot.gain], params[slot.reso]
    if stock[slot.gain] == 0 and #slots < #booms then table.insert(slots, slot) end
  end
end

function M.getStock() return stock end

-- Degrees C, at revs from 0 = idle to 1 = rev limit. A colder pipe cools the gas: halfway to the
-- heat the game gives the exhaust.
local function getGasHeat(revs)
  local heat = idleHeat + (limitHeat - idleHeat) * revs
  local pipe = engine.thermals.exhaustTemperature or heat
  return pipe < heat and (heat + pipe) / 2 or heat
end

-- In Hz, of the tone with this many quarter waves in the pipe. heat: of the gas in the pipe, degrees C
local function getBoomFrequency(quarterWaves, heat)
  local soundSpeed = 19.7 * math.sqrt(heat + 273) -- m/s in exhaust gas
  return quarterWaves * soundSpeed / (4 * pipeLength)
end

-- The pipe's tone that the firing pulses are nearest to at cruising revs, as a number of quarter waves.
local function getCruiseTone()
  local idle = engine.idleRPM or 0
  local firing = math.max(firingPerRPM * (idle + cruiseShare * math.max(engine.maxRPM - idle, 0)), 1)
  local heat = idleHeat + (limitHeat - idleHeat) * cruiseShare
  local nearest, smallestGap
  for quarterWaves = 1, 9, 2 do
    local gap = math.abs(math.log(getBoomFrequency(quarterWaves, heat) / firing))
    if not smallestGap or gap < smallestGap then nearest, smallestGap = quarterWaves, gap end
  end
  return nearest
end

function M.setPipe(pipeEnds)
  local nodes, start = v.data.nodes, v.data.nodes[engine.engineNodeID]
  local length = 0
  for _, pipeEnd in ipairs(pipeEnds) do
    local tip = nodes[pipeEnd.finish]
    if start and tip then length = math.max(length, (tip.pos - start.pos):length() * pipeDetour) end
  end
  pipeLength = length > 0 and math.min(math.max(length, shortestPipe), longestPipe) or nil
  firstTone = pipeLength and getCruiseTone() or nil
end

-- 0 = coasting or idling, 1 = full load. Smoothed by the game, which uses it for its own sound.
function M.getLoad()
  local load = engine.soundLoadSmoother and engine.soundLoadSmoother:value() or engine.instantEngineLoad or 0
  return clamp01((load - idleLoad) / (1 - idleLoad))
end

-- 0 = idle speed, 1 = rev limit
local function getRevs()
  local idle = engine.idleRPM or 0
  return clamp01(((engine.outputRPM or 0) - idle) / math.max(engine.maxRPM - idle, 1))
end

-- The revs the engine of [1] would turn at: this engine's rev limit counts as that one's.
local function getMeasuredRevs()
  local revs = (engine.outputRPM or 0) / math.max(engine.maxRPM, 1) * measuredLimit
  return math.min(math.max(revs, lowestRevs), measuredLimit)
end

-- dB that an open pipe is louder than a silenced one, in the game's scale.
local function getPipeGain(revs)
  return gameScale * (silencerLoss + lossPerTenfold * math.log10(revs / 1000))
end

-- dB of high tones that an open pipe has more, in the game's scale.
local function getHighTones(revs)
  return gameScale * (highLoss + highPerTenfold * math.log10(math.max(revs, highFrom) / highFrom))
end

-- The pulses of few cylinders are far apart and stand out more.
local function getPulseGain()
  local cylinders = firingPerRPM * 120
  return cylinders <= 4 and 3 or cylinders <= 6 and 2 or 1
end

-- An engine whose own tone needs both tone controls has none free for the pipe. Its firing pulses
-- are raised instead while they pass a tone of the pipe. Returns dB.
local function getPulseBoom(heat)
  if not firstTone or #slots > 0 then return 0 end
  local firing = math.max(firingPerRPM * (engine.outputRPM or 0), 1)
  local gain = 0
  for i, boom in ipairs(booms) do
    local octaves = math.log(firing / getBoomFrequency(firstTone + 2 * (i - 1), heat)) / math.log(2)
    gain = gain + boom.gain * math.exp(-(octaves / pulseBoomWidth) ^ 2)
  end
  return gain
end

local function raise(value, gain)
  return math.max(value, math.min(value + gain, highestGain))
end

-- Never duller than the exhaust that is fitted.
function M.getTone()
  local load, revs = M.getLoad(), getRevs()
  local rasp = getHighTones(getMeasuredRevs()) * fuel.rasp * raspShare * (unloadedRasp + (1 - unloadedRasp) * load)
  tone.eq_a_gain = raise(stock.eq_a_gain, fuel.bass)
  tone.eq_b_gain = raise(stock.eq_b_gain, rasp)
  local heat = getGasHeat(revs)
  tone.eq_e_gain = raise(stock.eq_e_gain, getPulseGain() * (1.5 - revs) + getPulseBoom(heat))
  for i, slot in ipairs(slots) do
    local boom = firstTone and booms[i]
    tone[slot.freq] = boom and sounds.hzToFMODHz(getBoomFrequency(firstTone + 2 * (i - 1), heat)) or stock[slot.freq]
    tone[slot.gain], tone[slot.reso] = boom and boom.gain or stock[slot.gain], boom and boom.width or stock[slot.reso]
  end
  return tone
end

-- dB that the pipe is louder than a silenced one at full load at the rev limit, without a turbo.
function M.getTopGain()
  return getPipeGain(measuredLimit)
end

-- dB, 0 at full load at the rev limit
function M.getLoudness()
  local load = M.getLoad()
  local coasting = math.max(1 - load / coastLoad, 0) * math.min(getRevs() / coastRevs, 1)
  local quieter = loadRise * (1 - load) + coastDrop * coasting
  return getPipeGain(getMeasuredRevs()) - getPipeGain(measuredLimit) - quieter
end

return M
