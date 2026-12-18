-- SimpleTune (vehicle side): straight pipe exhaust sound.
-- Responsibility: make the engine sound as if its exhaust were one open pipe, without
-- changing a part or the car's looks. What it does to the torque is up to exhaustFlow.lua.
--
-- How the game makes exhaust sound: every engine has a recording of its bare, open
-- exhaust. The pipe's nodes then say how much each muffler, catalyst and resonator
-- closes it ("openness", 1 = open), how much quieter it gets (dB) and how much of a
-- backfire is heard. A straight pipe therefore plays the recording as it is, and adds
-- what an empty pipe does on top:
--   * the turbo stays, and its turbine still breaks up the pulses, so a turbo engine
--     ends up a little quieter and duller than one without, most with a small turbo
--   * nothing soaks up the high tones any more: more rasp, least with a diesel
--   * the single firing pulses come through, most clearly with few cylinders
--   * the pipe booms at its own tone, which depends on its length (the drone)
--   * no catalyst burns the leftover fuel, so it pops in the pipe when you lift off

local M = {}

local exhaustTurbo = require("simpleTune/exhaustTurbo")

local soundSpeed = 480 -- m/s in hot exhaust gas
local pipeDetour = 1.2 -- a pipe is longer than the straight line from engine to tip
local shortestPipe, longestPipe = 1, 6 -- meters
local droneGain, droneWidth = 3, 0.3 -- dB
local highestGain = 8 -- dB, no tone control ends up higher than this

-- What the turbine still takes away, for a small and a big turbo.
local turboRange = {
  openness = {0.7, 0.9}, gain = {-1.5, -0.5}, -- dB
  backfire = {0.6, 0.8}, backfireTone = {0.7, 0.9}, rasp = {0.4, 0.6}
}

-- Tone, in dB on top of the engine's own.
local tones = {
  gasoline = {bass = 2, rasp = 3, popping = 1.5},
  diesel = {bass = 3, rasp = 1, popping = 1}
}
local turboPoppingShare = 0.85
local mostPopping = 2

local engine         -- nil if this engine's exhaust sound can't be changed
local turbo          -- {openness, gain, backfire, backfireTone, rasp}, nil without a turbo
local stockTone      -- the sound settings the engine came with
local stockPopping   -- {instant, sustained}
local stockNodes = setmetatable({}, {__mode = "k"}) -- pipe end -> the values it came with
local isStraight = false
local knownEnds, knownCount -- the pipe ends that were last changed
local noEnds = {}

local function getParams()
  local config = engine.soundConfiguration and engine.soundConfiguration.exhaust
  return config and config.params
end

function M.init(device)
  if not device.engineSoundIDExhaust or not device.thermals or not device.exhaustEndNodesChanged then return end
  local config = device.soundConfiguration and device.soundConfiguration.exhaust
  local params = config and config.params
  if not params or not params.eq_a_gain or not params.base_gain then return end
  stockTone = {
    eq_a_gain = params.eq_a_gain, eq_b_gain = params.eq_b_gain, eq_e_gain = params.eq_e_gain,
    eq_c_freq = params.eq_c_freq, eq_c_gain = params.eq_c_gain, eq_c_reso = params.eq_c_reso
  }
  stockPopping = {instant = device.instantAfterFireCoef or 0, sustained = device.sustainedAfterFireCoef or 0}
  turbo = nil
  if exhaustTurbo.isFitted() then
    turbo = {}
    for name, range in pairs(turboRange) do turbo[name] = range[1] + (range[2] - range[1]) * exhaustTurbo.getSize() end
  end
  engine = device
end

function M.isSupported() return engine ~= nil end

local function getCylinderCount()
  local coef = getParams().fundamentalFrequencyRPMCoef
  return coef and coef * 120 or 6
end

-- The pulses of few cylinders are far apart and stand out more.
local function getPulseGain()
  local cylinders = getCylinderCount()
  return cylinders <= 4 and 3 or cylinders <= 6 and 2 or 1
end

-- An open pipe booms at the tone whose half wave fits in it. Returns Hz, nil without a pipe.
local function getDroneFrequency(pipeEnds)
  local nodes, start = v.data.nodes, v.data.nodes[engine.engineNodeID]
  local length = 0
  for _, pipeEnd in ipairs(pipeEnds) do
    local tip = nodes[pipeEnd.finish]
    if start and tip then length = math.max(length, (tip.pos - start.pos):length() * pipeDetour) end
  end
  if length <= 0 then return nil end
  return soundSpeed / (2 * math.min(math.max(length, shortestPipe), longestPipe))
end

local function raise(stock, gain)
  return math.max(stock, math.min(stock + gain, highestGain))
end

-- Never more closed, quieter or duller than the exhaust that is fitted.
local function openEnd(pipeEnd)
  local stock = stockNodes[pipeEnd]
  if not stock then
    stock = {
      openness = pipeEnd.exhaustAudioOpennessCoef, gain = pipeEnd.exhaustAudioGainChange,
      backfire = pipeEnd.afterFireAudioCoef, backfireVolume = pipeEnd.afterFireVolumeCoef, backfireTone = pipeEnd.afterFireMufflingCoef
    }
    stockNodes[pipeEnd] = stock
  end
  pipeEnd.exhaustAudioOpennessCoef = isStraight and math.max(stock.openness, turbo and turbo.openness or 1) or stock.openness
  pipeEnd.exhaustAudioGainChange = isStraight and math.max(stock.gain, turbo and turbo.gain or 0) or stock.gain
  pipeEnd.afterFireAudioCoef = isStraight and math.max(stock.backfire, turbo and turbo.backfire or 1) or stock.backfire
  pipeEnd.afterFireVolumeCoef = isStraight and math.max(stock.backfireVolume, 1) or stock.backfireVolume
  pipeEnd.afterFireMufflingCoef = isStraight and math.max(stock.backfireTone, turbo and turbo.backfireTone or 1) or stock.backfireTone
end

local function getTone(pipeEnds)
  if not isStraight then return stockTone end
  local fuel = tones[engine.requiredEnergyType] or tones.gasoline
  local tone = {
    eq_a_gain = raise(stockTone.eq_a_gain, fuel.bass),
    eq_b_gain = raise(stockTone.eq_b_gain, fuel.rasp * (turbo and turbo.rasp or 1)),
    eq_e_gain = raise(stockTone.eq_e_gain, getPulseGain()),
    eq_c_freq = stockTone.eq_c_freq, eq_c_gain = stockTone.eq_c_gain, eq_c_reso = stockTone.eq_c_reso
  }
  -- This tone control is free on many engines. Where the engine's own sound needs it, it stays.
  local drone = getDroneFrequency(pipeEnds)
  if drone and stockTone.eq_c_gain == 0 then
    tone.eq_c_freq, tone.eq_c_gain, tone.eq_c_reso = sounds.hzToFMODHz(drone), droneGain, droneWidth
  end
  return tone
end

-- revLimiter.lua puts both values back to stock, or higher for its "pop" style, every
-- time the settings are applied. This runs after it and only ever raises them.
local function setPopping()
  if not isStraight then return end
  local fuel = tones[engine.requiredEnergyType] or tones.gasoline
  local factor = math.max(fuel.popping * (turbo and turboPoppingShare or 1), 1)
  engine.instantAfterFireCoef = math.max(engine.instantAfterFireCoef or 0, math.min(stockPopping.instant * factor, mostPopping))
  engine.sustainedAfterFireCoef = math.max(engine.sustainedAfterFireCoef or 0, math.min(stockPopping.sustained * factor, mostPopping))
end

local function refresh()
  local pipeEnds = engine.thermals.exhaustEndNodes or noEnds
  for _, pipeEnd in ipairs(pipeEnds) do openEnd(pipeEnd) end
  engine:exhaustEndNodesChanged(pipeEnds) -- the game works out loudness and openness from the pipe ends

  local current = getParams()
  local params = shallowcopy(getTone(pipeEnds))
  params.base_gain, params.base_muffled = current.base_gain, current.base_muffled
  if isStraight and #pipeEnds == 0 then -- an engine without a modelled pipe counts as fully closed
    params.base_gain = (engine.exhaustMainGain or 0) + (turbo and turbo.gain or 0)
    params.base_muffled = (engine.exhaustAudioMufflingMinCoef or 0) + (engine.exhaustAudioMufflingCoefRange or 1) * (1 - (turbo and turbo.openness or 1))
  end
  params.gainOffset, params.mufflingOffset = 0, 0
  params.gainOffsetRevLimiter, params.mufflingOffsetRevLimiter = current.gainOffsetRevLimiter or 0, current.mufflingOffsetRevLimiter or 0
  engine:setEngineSoundParameterList(engine.engineSoundIDExhaust, params, "exhaust")
  setPopping()
  knownEnds, knownCount = pipeEnds, #pipeEnds
end

-- mode: "straight", anything else is the fitted exhaust
function M.apply(mode)
  if not engine then return end
  local wanted = mode == "straight"
  if not wanted and not isStraight then return end
  isStraight = wanted
  refresh()
end

-- Call every frame.
function M.update()
  if not isStraight then return end
  -- A reset or a pipe that broke off gives the car new pipe ends.
  local pipeEnds = engine.thermals.exhaustEndNodes or noEnds
  if pipeEnds ~= knownEnds or #pipeEnds ~= knownCount then
    refresh()
    return
  end
  -- A straight pipe has no valves for the car's drive modes to close.
  local params = getParams()
  if params.mufflingOffset ~= 0 or params.gainOffset ~= 0 then engine:setExhaustGainMufflingOffset(0, 0) end
end

return M
