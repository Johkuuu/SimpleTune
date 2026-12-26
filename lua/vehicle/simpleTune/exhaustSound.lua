-- SimpleTune (vehicle side): straight pipe exhaust sound.
-- Responsibility: make the engine sound as if its exhaust were one open pipe, without
-- changing a part or the car's looks, and put everything back. What it sounds like is up to
-- exhaustVoice.lua (which sound) and exhaustVoiceTone.lua or exhaustTone.lua (its tone and loudness),
-- the pops to exhaustCrackle.lua, what the pipe does to the torque to exhaustFlow.lua.
--
-- How the game makes exhaust sound: every engine has a sound with a muffling control. The pipe's
-- nodes say how much each muffler, catalyst and resonator closes it ("openness", 1 = open), how much
-- quieter it gets (dB) and how much of a backfire is heard. A straight pipe opens all of it, plays
-- louder than the game does and sets tone and loudness every frame.
--
-- Only an engine whose sound has no voice still depends on the openness and gain of its nodes. The turbo
-- stays, and its turbine still breaks up the pulses, so such an engine ends up a little closed, quieter
-- and duller with one, most with a small turbo.

local M = {}

local exhaustCrackle = require("simpleTune/exhaustCrackle")
local exhaustPipe = require("simpleTune/exhaustPipe")
local exhaustTone = require("simpleTune/exhaustTone")
local exhaustTurbo = require("simpleTune/exhaustTurbo")
local exhaustVoice = require("simpleTune/exhaustVoice")
local exhaustVoiceTone = require("simpleTune/exhaustVoiceTone")

local quietestGain, loudestGain = -30, 10 -- dB, all the game's sound engine takes
local smallestStep = {freq = 2, gain = 0.2, reso = 0.01} -- smaller changes are not sent to the game

-- What the turbine still takes away, for a small and a big turbo. Measurements only say that a
-- turbine quiets the more the narrower it is, so the amounts are estimates.
local turboRange = {
  openness = {0.88, 0.96}, loss = {3, 1.5}, -- dB
  backfire = {0.6, 0.8}, backfireTone = {0.7, 0.9}, rasp = {0.65, 0.85}
}

local engine         -- nil if this engine's exhaust sound can't be changed
local voice          -- nil for an engine whose sound has none, see exhaustVoices.lua
local turbo          -- {openness, loss, backfire, backfireTone, rasp}, nil without a turbo
local openGain = 0   -- dB, how much louder than its recording the pipe gets at full load at the rev limit, without a voice
local stockSound     -- the settings of the sound the engine came with
local stockNodes = setmetatable({}, {__mode = "k"}) -- pipe end -> the values it came with
local stockSendSound, stockSetValves -- the engine's own functions, see setHooks
local valves -- {muffling, gain}: how the car's drive mode wants its exhaust valves
local fittedGain = 0 -- dB, the loudness with the fitted exhaust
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
  stockSendSound, stockSetValves = device.setEngineSoundParameterList, device.setExhaustGainMufflingOffset
  stockSound = {onLoadGain = params.onLoadGain, offLoadGain = params.offLoadGain}
  for name, value in pairs(params) do
    if name:find("^eq_") then stockSound[name] = value end
  end
  turbo = nil
  local turboSize = exhaustTurbo.isFitted() and exhaustTurbo.getSize() or nil
  if turboSize then
    turbo = {}
    for name, range in pairs(turboRange) do turbo[name] = range[1] + (range[2] - range[1]) * turboSize end
  end
  exhaustPipe.init(device, params)
  exhaustTone.init(device, params, turbo and turbo.rasp or 1)
  openGain = exhaustTone.getTopGain() - (turbo and turbo.loss or 0)
  voice = exhaustVoice.init(device)
  if voice then exhaustVoiceTone.init(device, voice, turboSize) end
  exhaustCrackle.init(device, turbo ~= nil)
  engine = device
end

function M.isSupported() return engine ~= nil end

local function getTone()
  return voice and exhaustVoiceTone.getTone() or exhaustTone.getTone()
end

-- dB. A sound without a voice is never quieter than with the fitted exhaust. A voice has no such limit: it
-- follows the rise with the revs, so at low revs it can be quieter than the game's most open race exhausts.
local function getLoudness(params)
  local gain
  if voice then
    gain = exhaustVoiceTone.getGain()
  else
    gain = math.max(params.base_gain + exhaustTone.getLoudness(), fittedGain)
  end
  return math.min(math.max(gain + params.gainOffset + params.gainOffsetRevLimiter, quietestGain), loudestGain)
end

-- The game plays no exhaust above 0 dB. Its sound engine takes more, so the real loudness is sent
-- right after the game's own. A voice is only heard at its own muffling, also while the rev limiter works.
local function sendOpen(device, soundID, params, reference)
  if reference == "exhaust" and voice then params.base_muffled, params.mufflingOffsetRevLimiter = voice.muffling, 0 end
  stockSendSound(device, soundID, params, reference)
  if reference == "exhaust" then device:setEngineSoundParameter(soundID, "main_gain", getLoudness(params), "exhaust") end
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
  engine.setEngineSoundParameterList = isStraight and sendOpen or stockSendSound
  engine.setExhaustGainMufflingOffset = isStraight and keepValves or stockSetValves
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
  pipeEnd.exhaustAudioGainChange = isStraight and math.max(stock.gain, openGain) or stock.gain
  pipeEnd.afterFireAudioCoef = isStraight and math.max(stock.backfire, turbo and turbo.backfire or 1) or stock.backfire
  pipeEnd.afterFireVolumeCoef = isStraight and math.max(stock.backfireVolume, 1) or stock.backfireVolume
  pipeEnd.afterFireMufflingCoef = isStraight and math.max(stock.backfireTone, turbo and turbo.backfireTone or 1) or stock.backfireTone
end

local function refresh()
  local pipeEnds = engine.thermals.exhaustEndNodes or noEnds
  local loudestEnd
  for _, pipeEnd in ipairs(pipeEnds) do
    openEnd(pipeEnd)
    loudestEnd = math.max(loudestEnd or stockNodes[pipeEnd].gain, stockNodes[pipeEnd].gain)
  end
  fittedGain = math.min((engine.exhaustMainGain or 0) + (loudestEnd or 0), 0)
  exhaustPipe.setEnds(pipeEnds)
  if voice then (isStraight and exhaustVoice.start or exhaustVoice.stop)(pipeEnds) end
  engine:exhaustEndNodesChanged(pipeEnds) -- the game works out loudness and openness from the pipe ends

  local current = getParams()
  local params = shallowcopy(stockSound)
  if isStraight then
    for name, value in pairs(getTone()) do params[name] = value end
  end
  params.base_gain, params.base_muffled = current.base_gain, current.base_muffled
  if isStraight and #pipeEnds == 0 then -- an engine without a modelled pipe counts as fully closed
    params.base_gain = (engine.exhaustMainGain or 0) + openGain
    params.base_muffled = (engine.exhaustAudioMufflingMinCoef or 0) + (engine.exhaustAudioMufflingCoefRange or 1) * (1 - (turbo and turbo.openness or 1))
  end
  params.gainOffset, params.mufflingOffset = isStraight and 0 or valves.gain, isStraight and 0 or valves.muffling
  params.gainOffsetRevLimiter, params.mufflingOffsetRevLimiter = current.gainOffsetRevLimiter or 0, current.mufflingOffsetRevLimiter or 0
  engine:setEngineSoundParameterList(engine.engineSoundIDExhaust, params, "exhaust")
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
  exhaustCrackle.apply(isStraight)
  refresh()
end

-- Back to the fitted exhaust after an error (see tuning.lua). The engine's own functions and
-- values are put back first, as sending the sound to the game may be what fails.
function M.cleanup()
  if not engine or not isStraight then return end
  isStraight = false
  setHooks()
  exhaustCrackle.apply(false)
  for pipeEnd in pairs(stockNodes) do openEnd(pipeEnd) end
  refresh()
end

-- Sends one value if it differs enough from the last one the game got.
local function follow(params, name, value)
  if math.abs(value - (params[name] or 0)) <= (smallestStep[name:match("%a+$")] or 0) then return end
  engine:setEngineSoundParameter(engine.engineSoundIDExhaust, name, value, "exhaust")
end

-- Call every frame.
function M.update(dt)
  if not isStraight then return end
  -- A reset or a pipe that broke off gives the car new pipe ends.
  local pipeEnds = engine.thermals.exhaustEndNodes or noEnds
  if pipeEnds ~= knownEnds or #pipeEnds ~= knownCount then refresh() end
  local params = getParams()
  for name, value in pairs(getTone()) do follow(params, name, value) end
  follow(params, "main_gain", getLoudness(params))
  exhaustCrackle.update(dt, pipeEnds)
end

return M
