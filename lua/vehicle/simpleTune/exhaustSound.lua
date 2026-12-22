-- SimpleTune (vehicle side): straight pipe exhaust sound.
-- Responsibility: make the engine sound as if its exhaust were one open pipe, without
-- changing a part or the car's looks. What it does to the torque is up to exhaustFlow.lua.
--
-- How the game makes exhaust sound: every engine has a recording of its bare, open
-- exhaust. The pipe's nodes then say how much each muffler, catalyst and resonator
-- closes it ("openness", 1 = open), how much quieter it gets (dB) and how much of a
-- backfire is heard. A straight pipe therefore plays the recording fully open, louder
-- than the game does, and adds what an empty pipe does on top:
--   * the turbo stays, and its turbine still breaks up the pulses, so a turbo engine
--     ends up quieter and duller than one without, most with a small turbo
--   * nothing soaks up the high tones any more: more rasp, least with a diesel
--   * the single firing pulses come through, most clearly with few cylinders
--   * the pipe booms at its own tone, which depends on its length (the drone)
--   * no catalyst burns the leftover fuel, so it pops in the pipe when you lift
--     off, a little even with an engine that never does so with its own exhaust

local M = {}

local exhaustTurbo = require("simpleTune/exhaustTurbo")

local soundSpeed = 480 -- m/s in hot exhaust gas
local pipeDetour = 1.2 -- a pipe is longer than the straight line from engine to tip
local shortestPipe, longestPipe = 1, 6 -- meters
local droneGain, droneWidth = 3, 0.3 -- dB
local highestGain = 12 -- dB, no tone control ends up higher than this
local openGain = 4.5 -- dB, how much louder than its recording an engine without a turbo gets
local loudestGain = 10 -- dB, the most the game's sound engine takes

-- What the turbine still takes away, for a small and a big turbo.
local turboRange = {
  openness = {0.88, 0.96}, gain = {1.5, 3}, -- dB
  backfire = {0.6, 0.8}, backfireTone = {0.7, 0.9}, rasp = {0.65, 0.85}
}

-- Tone, in dB on top of the engine's own. Popping is a factor on the engine's own, and
-- leastPopping is for engines that have little or none: with 0.8 a lift-off is just loud enough
-- for the game to play it from about 5700 RPM on, with 0.3 it never is.
local tones = {
  gasoline = {bass = 2, rasp = 5.5, popping = 1.5, leastPopping = 0.8},
  diesel = {bass = 3, rasp = 1, popping = 1, leastPopping = 0}
}
local turboPoppingShare = 0.85
local mostPopping = 2

local engine         -- nil if this engine's exhaust sound can't be changed
local turbo          -- {openness, gain, backfire, backfireTone, rasp}, nil without a turbo
local stockTone      -- the sound settings the engine came with
local stockPopping   -- {instant, sustained}
local stockNodes = setmetatable({}, {__mode = "k"}) -- pipe end -> the values it came with
local stockSendSound, stockSetValves -- the engine's own functions, see setHooks
local valves -- {muffling, gain}: how the car's drive mode wants its exhaust valves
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
  stockSendSound, stockSetValves = device.setEngineSoundParameterList, device.setExhaustGainMufflingOffset
  turbo = nil
  if exhaustTurbo.isFitted() then
    turbo = {}
    for name, range in pairs(turboRange) do turbo[name] = range[1] + (range[2] - range[1]) * exhaustTurbo.getSize() end
  end
  engine = device
end

function M.isSupported() return engine ~= nil end

-- The game plays no exhaust above 0 dB, and nearly every engine is already there with an open
-- pipe. Its sound engine takes more, so the real loudness is sent right after the game's own.
local function sendLouder(device, soundID, params, reference)
  stockSendSound(device, soundID, params, reference)
  if reference ~= "exhaust" then return end
  local gain = params.base_gain + params.gainOffset + params.gainOffsetRevLimiter
  if gain > 0 then device:setEngineSoundParameter(soundID, "main_gain", math.min(gain, loudestGain), "exhaust") end
end

-- A straight pipe has no valves for the car's drive modes to close. What they ask for is
-- kept for the fitted exhaust.
local function keepValves(_, muffling, gain)
  valves.muffling, valves.gain = muffling, gain
end

local function setHooks()
  if isStraight then
    local params = getParams()
    valves = {muffling = params.mufflingOffset or 0, gain = params.gainOffset or 0}
  end
  engine.setEngineSoundParameterList = isStraight and sendLouder or stockSendSound
  engine.setExhaustGainMufflingOffset = isStraight and keepValves or stockSetValves
end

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
  pipeEnd.exhaustAudioGainChange = isStraight and math.max(stock.gain, turbo and turbo.gain or openGain) or stock.gain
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

-- revLimiter.lua puts both values back to stock every time the settings are applied. This runs after it.
local function setPopping()
  if not isStraight then
    engine.instantAfterFireCoef, engine.sustainedAfterFireCoef = stockPopping.instant, stockPopping.sustained
    return
  end
  local fuel = tones[engine.requiredEnergyType] or tones.gasoline
  local share = turbo and turboPoppingShare or 1
  local factor = math.max(fuel.popping * share, 1)
  local instant = math.max(stockPopping.instant * factor, fuel.leastPopping * share)
  engine.instantAfterFireCoef = math.max(stockPopping.instant, math.min(instant, mostPopping))
  engine.sustainedAfterFireCoef = math.max(stockPopping.sustained, math.min(stockPopping.sustained * factor, mostPopping))
end

local function refresh()
  local pipeEnds = engine.thermals.exhaustEndNodes or noEnds
  for _, pipeEnd in ipairs(pipeEnds) do openEnd(pipeEnd) end
  engine:exhaustEndNodesChanged(pipeEnds) -- the game works out loudness and openness from the pipe ends

  local current = getParams()
  local params = shallowcopy(getTone(pipeEnds))
  params.base_gain, params.base_muffled = current.base_gain, current.base_muffled
  if isStraight and #pipeEnds == 0 then -- an engine without a modelled pipe counts as fully closed
    params.base_gain = (engine.exhaustMainGain or 0) + (turbo and turbo.gain or openGain)
    params.base_muffled = (engine.exhaustAudioMufflingMinCoef or 0) + (engine.exhaustAudioMufflingCoefRange or 1) * (1 - (turbo and turbo.openness or 1))
  end
  params.gainOffset, params.mufflingOffset = isStraight and 0 or valves.gain, isStraight and 0 or valves.muffling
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
  if wanted ~= isStraight then
    isStraight = wanted
    setHooks()
  end
  refresh()
end

-- Call every frame.
function M.update()
  if not isStraight then return end
  -- A reset or a pipe that broke off gives the car new pipe ends.
  local pipeEnds = engine.thermals.exhaustEndNodes or noEnds
  if pipeEnds ~= knownEnds or #pipeEnds ~= knownCount then refresh() end
end

return M
