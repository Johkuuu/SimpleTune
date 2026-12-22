-- SimpleTune (vehicle side): straight pipe exhaust sound.
-- Responsibility: make the engine sound as if its exhaust were one open pipe, without
-- changing a part or the car's looks. How the tone follows load and revs is up to
-- exhaustTone.lua, what the pipe does to the torque up to exhaustFlow.lua.
--
-- How the game makes exhaust sound: every engine has a recording of its bare, open
-- exhaust. The pipe's nodes then say how much each muffler, catalyst and resonator
-- closes it ("openness", 1 = open), how much quieter it gets (dB) and how much of a
-- backfire is heard. A straight pipe therefore plays the recording fully open, louder
-- than the game does, and adds what an empty pipe does on top:
--   * the turbo stays, and its turbine still breaks up the pulses, so a turbo engine
--     ends up quieter and duller than one without, most with a small turbo
--   * nothing soaks up the high tones any more: more rasp, least with a diesel
--   * the single firing pulses come through, and the pipe booms at its own tone
--   * no catalyst burns the leftover fuel, so it pops in the pipe when you lift
--     off, a little even with an engine that never does so with its own exhaust.
--     No two pops are equally loud

local M = {}

local exhaustTone = require("simpleTune/exhaustTone")
local exhaustTurbo = require("simpleTune/exhaustTurbo")

local loudestGain = 10 -- dB, the most the game's sound engine takes
local smallestStep = {freq = 2, gain = 0.2, reso = 0.01} -- smaller changes are not sent to the game

-- What the turbine still takes away, for a small and a big turbo. Measurements only say that a
-- turbine quiets the more the narrower it is, so the amounts are estimates.
local turboRange = {
  openness = {0.88, 0.96}, loss = {3, 1.5}, -- dB
  backfire = {0.6, 0.8}, backfireTone = {0.7, 0.9}, rasp = {0.65, 0.85}
}

-- A factor on the engine's own popping, and the least for engines that have little or none: with
-- 0.8 a lift-off is just loud enough for the game to play it from about 5700 RPM on, with 0.3 it never is.
local popping = {gasoline = {factor = 1.5, least = 0.8}, diesel = {factor = 1, least = 0}}
local turboPoppingShare = 0.85
local mostPopping = 2
local quietestPop, loudestPop = 0.55, 1.2 -- each pop is somewhere between these, times the volume of the pipe

local engine         -- nil if this engine's exhaust sound can't be changed
local turbo          -- {openness, loss, backfire, backfireTone, rasp}, nil without a turbo
local openGain = 0   -- dB, how much louder than its recording the pipe gets at full load at the rev limit
local stockPopping   -- {instant, sustained}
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
  stockPopping = {instant = device.instantAfterFireCoef or 0, sustained = device.sustainedAfterFireCoef or 0}
  stockSendSound, stockSetValves = device.setEngineSoundParameterList, device.setExhaustGainMufflingOffset
  turbo = nil
  if exhaustTurbo.isFitted() then
    turbo = {}
    for name, range in pairs(turboRange) do turbo[name] = range[1] + (range[2] - range[1]) * exhaustTurbo.getSize() end
  end
  exhaustTone.init(device, params, turbo and turbo.rasp or 1)
  openGain = exhaustTone.getTopGain() - (turbo and turbo.loss or 0)
  engine = device
end

function M.isSupported() return engine ~= nil end

-- Never quieter than the fitted exhaust.
local function getLoudness(params)
  local gain = params.base_gain + exhaustTone.getLoudness() + params.gainOffset + params.gainOffsetRevLimiter
  return math.min(math.max(gain, fittedGain), loudestGain)
end

-- The game plays no exhaust above 0 dB, and nearly every engine is already there with an open
-- pipe. Its sound engine takes more, so the real loudness is sent right after the game's own.
local function sendLouder(device, soundID, params, reference)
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
  engine.setEngineSoundParameterList = isStraight and sendLouder or stockSendSound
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

-- revLimiter.lua puts both values back to stock every time the settings are applied. This runs after it.
local function setPopping()
  if not isStraight then
    engine.instantAfterFireCoef, engine.sustainedAfterFireCoef = stockPopping.instant, stockPopping.sustained
    return
  end
  local fuel = popping[engine.requiredEnergyType] or popping.gasoline
  local share = turbo and turboPoppingShare or 1
  local factor = math.max(fuel.factor * share, 1)
  local instant = math.max(stockPopping.instant * factor, fuel.least * share)
  engine.instantAfterFireCoef = math.max(stockPopping.instant, math.min(instant, mostPopping))
  engine.sustainedAfterFireCoef = math.max(stockPopping.sustained, math.min(stockPopping.sustained * factor, mostPopping))
end

local function refresh()
  local pipeEnds = engine.thermals.exhaustEndNodes or noEnds
  local loudestEnd
  for _, pipeEnd in ipairs(pipeEnds) do
    openEnd(pipeEnd)
    loudestEnd = math.max(loudestEnd or stockNodes[pipeEnd].gain, stockNodes[pipeEnd].gain)
  end
  fittedGain = math.min((engine.exhaustMainGain or 0) + (loudestEnd or 0), 0)
  exhaustTone.setPipe(pipeEnds)
  engine:exhaustEndNodesChanged(pipeEnds) -- the game works out loudness and openness from the pipe ends

  local current = getParams()
  local params = shallowcopy(isStraight and exhaustTone.getTone() or exhaustTone.getStock())
  params.base_gain, params.base_muffled = current.base_gain, current.base_muffled
  if isStraight and #pipeEnds == 0 then -- an engine without a modelled pipe counts as fully closed
    params.base_gain = (engine.exhaustMainGain or 0) + openGain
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

-- Back to the fitted exhaust after an error (see tuning.lua). The engine's own functions and
-- values are put back first, as sending the sound to the game may be what fails.
function M.cleanup()
  if not engine or not isStraight then return end
  isStraight = false
  setHooks()
  setPopping()
  for pipeEnd in pairs(stockNodes) do openEnd(pipeEnd) end
  refresh()
end

-- Sends one value if it differs enough from the last one the game got.
local function follow(params, name, value)
  if math.abs(value - (params[name] or 0)) < (smallestStep[name:match("%a+$")] or 0) then return end
  engine:setEngineSoundParameter(engine.engineSoundIDExhaust, name, value, "exhaust")
end

local function varyPops(pipeEnds)
  for _, pipeEnd in ipairs(pipeEnds) do
    local stock = stockNodes[pipeEnd]
    if stock then pipeEnd.afterFireVolumeCoef = math.max(stock.backfireVolume, 1) * (quietestPop + (loudestPop - quietestPop) * math.random()) end
  end
end

-- Call every frame.
function M.update()
  if not isStraight then return end
  -- A reset or a pipe that broke off gives the car new pipe ends.
  local pipeEnds = engine.thermals.exhaustEndNodes or noEnds
  if pipeEnds ~= knownEnds or #pipeEnds ~= knownCount then refresh() end
  local params = getParams()
  for name, value in pairs(exhaustTone.getTone()) do follow(params, name, value) end
  follow(params, "main_gain", getLoudness(params))
  varyPops(pipeEnds)
end

return M
