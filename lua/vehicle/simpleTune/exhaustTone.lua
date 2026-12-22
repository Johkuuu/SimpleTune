-- SimpleTune (vehicle side): the tone of a straight pipe while driving.
-- Responsibility: work out the tone controls and the loudness of the open pipe from the
-- engine's load, revs and exhaust heat. exhaustSound.lua sends them to the game.
--
-- A muffler evens the sound out, an open pipe lets everything through:
--   * loudness: more load means more gas and more pressure left when the valve opens, so the
--     pipe is much louder under throttle than when it coasts or idles
--   * rasp: strong pulses grow steeper on their way down the pipe, which makes them sharp. That
--     takes load and revs, so it idles deep and gets raw only when it works
--   * firing pulses: far apart at idle, where each one is heard, and a tone of their own at high revs
--   * drone: the pipe booms at the tone whose half wave fits in it. Sound is faster in hot
--     gas, so that tone climbs as the exhaust heats up
-- The game's recordings hold a part of this already, so the amounts are moderate. They are
-- estimates.

local M = {}

local pipeDetour = 1.2 -- a pipe is longer than the straight line from engine to tip
local shortestPipe, longestPipe = 1, 6 -- meters
local droneGain, droneWidth = 3, 0.3 -- dB
local highestGain = 12 -- dB, no tone control ends up higher than this
local coldest, hottest = 50, 900 -- degrees C, of the exhaust gas
local pipeHeat = 0.75 -- the gas cools on its way: its average heat in the pipe, as a share of the engine's end
local loadDrop, revDrop = 2.5, 1 -- dB quieter without load, and at idle speed
local idleLoad = 0.25 -- the load an engine has when it only turns itself

-- In dB on top of the engine's own tone.
local tones = {gasoline = {bass = 2, rasp = 5.5}, diesel = {bass = 3, rasp = 1}}

local engine
local stock      -- the tone settings the engine came with
local fuel       -- its row of the table above
local raspShare = 1
local pipeLength -- meters, nil without a modelled pipe
local droneSlot  -- "c" or "d": the free tone control the drone gets, nil if the engine needs both
local tone = {}  -- what getTone returns, reused every frame

local function clamp01(value) return math.min(math.max(value, 0), 1) end

-- turboRasp: how much of the rasp a turbine lets through, 1 without a turbo
function M.init(device, params, turboRasp)
  engine, raspShare = device, turboRasp
  fuel = tones[device.requiredEnergyType] or tones.gasoline
  stock = {eq_a_gain = params.eq_a_gain, eq_b_gain = params.eq_b_gain, eq_e_gain = params.eq_e_gain}
  for _, slot in ipairs({"c", "d"}) do
    for _, kind in ipairs({"freq", "gain", "reso"}) do
      local name = "eq_" .. slot .. "_" .. kind
      stock[name] = params[name]
    end
  end
  droneSlot = stock.eq_c_gain == 0 and "c" or stock.eq_d_gain == 0 and "d" or nil
end

function M.getStock() return stock end

function M.setPipe(pipeEnds)
  local nodes, start = v.data.nodes, v.data.nodes[engine.engineNodeID]
  local length = 0
  for _, pipeEnd in ipairs(pipeEnds) do
    local tip = nodes[pipeEnd.finish]
    if start and tip then length = math.max(length, (tip.pos - start.pos):length() * pipeDetour) end
  end
  pipeLength = length > 0 and math.min(math.max(length, shortestPipe), longestPipe) or nil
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

-- The pulses of few cylinders are far apart and stand out more.
local function getPulseGain()
  local coef = engine.soundConfiguration.exhaust.params.fundamentalFrequencyRPMCoef
  local cylinders = coef and coef * 120 or 6
  return cylinders <= 4 and 3 or cylinders <= 6 and 2 or 1
end

local function getDroneFrequency()
  local heat = math.min(math.max(engine.thermals.exhaustTemperature or 0, coldest), hottest) * pipeHeat
  local soundSpeed = 19.7 * math.sqrt(heat + 273) -- m/s in exhaust gas
  return soundSpeed / (2 * pipeLength)
end

local function raise(value, gain)
  return math.max(value, math.min(value + gain, highestGain))
end

-- Never duller than the exhaust that is fitted.
function M.getTone()
  local load, revs = M.getLoad(), getRevs()
  tone.eq_a_gain = raise(stock.eq_a_gain, fuel.bass)
  tone.eq_b_gain = raise(stock.eq_b_gain, fuel.rasp * raspShare * (0.25 + 0.75 * load * (0.4 + 0.6 * revs)))
  tone.eq_e_gain = raise(stock.eq_e_gain, getPulseGain() * (1.5 - revs))
  if droneSlot then
    local freq, gain, reso = "eq_" .. droneSlot .. "_freq", "eq_" .. droneSlot .. "_gain", "eq_" .. droneSlot .. "_reso"
    tone[freq] = pipeLength and sounds.hzToFMODHz(getDroneFrequency()) or stock[freq]
    tone[gain], tone[reso] = pipeLength and droneGain or stock[gain], pipeLength and droneWidth or stock[reso]
  end
  return tone
end

-- dB, 0 at full load and full revs
function M.getLoudness()
  return -loadDrop * (1 - M.getLoad()) - revDrop * (1 - getRevs())
end

return M
