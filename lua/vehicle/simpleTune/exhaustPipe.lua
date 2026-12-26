-- SimpleTune (vehicle side): the straight pipe itself.
-- Responsibility: how long the open pipe is, how hot its gas gets, at which tones it booms, and how
-- hard the engine blows into it (revs, load, firing pulses). exhaustTone.lua and exhaustVoiceTone.lua
-- turn that into sound, exhaustCrackle.lua into pops.
--
-- The pipe is closed at the valves and open at the tip, so it booms where 1, 3, 5... quarter waves
-- fit in it. The sound's speed depends on the gas's heat. Measured on a four cylinder car (link in
-- the README): from low to high revs 400 to 700 C at the engine and 200 to 400 C at the tip, on
-- average 300 to 550 C. How much a cold pipe cools the gas is an estimate.

local M = {}

local pipeDetour = 1.2 -- a pipe is longer than the straight line from engine to tip
local shortestPipe, longestPipe = 1, 6 -- meters
local idleHeat, limitHeat = 300, 550 -- degrees C, the gas's average heat in the pipe at idle and at the rev limit
local cruiseShare = 0.2 -- of the rev range: where an engine spends most of its time
local boomWidth = 0.35 -- octaves around a tone of the pipe in which the firing pulses boom
local idleLoad = 0.25 -- the load an engine has when it only turns itself

local engine
local limitRPM = 1 -- the rev limit the engine came with: moving it changes nothing at the same revs
local firingPerRPM = 0.05 -- firing pulses per second for every RPM
local pipeLength -- meters, nil without a modelled pipe
local firstTone  -- quarter waves of the lowest tone of the pipe that is used, nil without a modelled pipe

local function clamp01(value) return math.min(math.max(value, 0), 1) end

function M.init(device, params)
  engine, pipeLength, firstTone = device, nil, nil
  firingPerRPM = params.fundamentalFrequencyRPMCoef or 0.05
  limitRPM = math.max(device.maxRPM, 1)
end

function M.getCylinders() return firingPerRPM * 120 end

-- 0 = coasting or idling, 1 = full load. Smoothed by the game, which uses it for its own sound.
function M.getLoad()
  local load = engine.soundLoadSmoother and engine.soundLoadSmoother:value() or engine.instantEngineLoad or 0
  return clamp01((load - idleLoad) / (1 - idleLoad))
end

-- 0 = idle speed, 1 = rev limit
function M.getRevs()
  local idle = engine.idleRPM or 0
  return clamp01(((engine.outputRPM or 0) - idle) / math.max(limitRPM - idle, 1))
end

-- 1 = the engine's own rev limit, more if it was raised and the engine turns faster
function M.getLimitShare() return (engine.outputRPM or 0) / limitRPM end

-- The revs of a measured engine that this engine's revs stand for: the rev limits count as equal.
function M.getScaledRPM(measuredLimit, lowestRPM)
  return math.min(math.max(M.getLimitShare() * measuredLimit, lowestRPM), measuredLimit)
end

-- Degrees C, at revs from 0 = idle to 1 = rev limit. A colder pipe cools the gas: halfway to the
-- heat the game gives the exhaust.
local function getGasHeat(revs)
  local heat = idleHeat + (limitHeat - idleHeat) * revs
  local pipe = engine.thermals.exhaustTemperature or heat
  return pipe < heat and (heat + pipe) / 2 or heat
end

-- In Hz, of the tone with this many quarter waves in the pipe. heat: of the gas in the pipe, degrees C
local function getFrequency(quarterWaves, heat)
  local soundSpeed = 19.7 * math.sqrt(heat + 273) -- m/s in exhaust gas
  return quarterWaves * soundSpeed / (4 * pipeLength)
end

-- The pipe's tone that the firing pulses are nearest to at cruising revs, as a number of quarter waves.
local function getCruiseTone()
  local idle = engine.idleRPM or 0
  local firing = math.max(firingPerRPM * (idle + cruiseShare * math.max(limitRPM - idle, 0)), 1)
  local heat = idleHeat + (limitHeat - idleHeat) * cruiseShare
  local nearest, smallestGap
  for quarterWaves = 1, 9, 2 do
    local gap = math.abs(math.log(getFrequency(quarterWaves, heat) / firing))
    if not smallestGap or gap < smallestGap then nearest, smallestGap = quarterWaves, gap end
  end
  return nearest
end

function M.setEnds(pipeEnds)
  local nodes, start = v.data.nodes, v.data.nodes[engine.engineNodeID]
  local length = 0
  for _, pipeEnd in ipairs(pipeEnds) do
    local tip = nodes[pipeEnd.finish]
    if start and tip then length = math.max(length, (tip.pos - start.pos):length() * pipeDetour) end
  end
  pipeLength = length > 0 and math.min(math.max(length, shortestPipe), longestPipe) or nil
  firstTone = pipeLength and getCruiseTone() or nil
end

-- In Hz: the pipe's first or second tone near cruising revs, now. Nil without a modelled pipe.
function M.getBoom(number)
  return firstTone and getFrequency(firstTone + 2 * (number - 1), getGasHeat(M.getRevs())) or nil
end

-- dB the firing pulses gain while they pass a tone of the pipe. gains: dB in the middle of each tone
function M.getPulseBoom(gains)
  if not firstTone then return 0 end
  local firing = math.max(firingPerRPM * (engine.outputRPM or 0), 1)
  local gain = 0
  for number, peak in ipairs(gains) do
    local octaves = math.log(firing / M.getBoom(number)) / math.log(2)
    gain = gain + peak * math.exp(-(octaves / boomWidth) ^ 2)
  end
  return gain
end

return M
