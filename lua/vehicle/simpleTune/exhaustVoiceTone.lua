-- SimpleTune (vehicle side): how a straight pipe's voice sounds while driving.
-- Responsibility: the tone and the loudness of a voice (exhaustVoices.lua) at the engine's revs and
-- load, with this car's pipe and turbo. exhaustSound.lua sends them to the game.
--
-- What sets two cars with the same voice apart:
--   * the pipe's length: its own tones are raised, see exhaustPipe.lua
--   * a turbo: a real turbine takes 5 to 10 dB off the loudness of an open pipe and most of that off
--     the high tones. Here it is 3 to 5 dB, a small one more than a big one, which is an estimate
-- Loudness: measured on a 1.5 l four cylinder with an open pipe (link in the README) it grows by 11.5 dB per
-- tenfold revs up to 2000 RPM and by 33.5 dB above. 0.75 of that is used, or an idling car could not be
-- heard. With the throttle shut an exhaust is 5 to 10 dB quieter at the same revs.

local M = {}

local exhaustPipe = require("simpleTune/exhaustPipe")
local rpms = require("simpleTune/exhaustVoices").rpm

local measuredLimit, lowestRevs, bendRevs = 6000, 1000, 2000 -- RPM of the measured engine
local lowRise, highRise = 11.5, 33.5 -- dB for every tenfold revs, below and above the bend
local revShare = 0.75
local coastDrop, coastRevs = 6, 3000 -- dB quieter with the throttle shut, reached this many RPM above idle
local turbineLoss, turbineRasp = {5, 3}, {2.5, 1.5} -- dB off the loudness and the high tones, for a small and a big turbo

local pulseGain = 1 -- dB more for the single firing pulses
local bassGain = 1 -- dB more for a recording's bass
local booms = {3.5, 2.5} -- dB, the pipe's two tones nearest to cruising revs
local boomWidth = 0.3 -- the game's scale from 0 = wide to 1 = narrow

local tones = {low = "eq_a_gain", body = "eq_c_gain", edge = "eq_d_gain", rasp = "eq_b_gain"} -- the voice's rows and their controls
local boomFrequency, boomGain = {"eq_c_freq", "eq_d_freq"}, {"eq_c_gain", "eq_d_gain"}

local engine, voice
local loss, dullness = 0, 0 -- dB, what the turbine takes
local tone = {} -- what getTone returns, reused every frame
local column, columnShare, load = 1, 0, 0 -- where in the voice's rows the engine is now

-- turboSize: 0 = small, 1 = big, nil without a turbo
function M.init(device, newVoice, turboSize)
  engine, voice = device, newVoice
  loss = turboSize and turbineLoss[1] + (turbineLoss[2] - turbineLoss[1]) * turboSize or 0
  dullness = turboSize and not voice.isTurbo and turbineRasp[1] + (turbineRasp[2] - turbineRasp[1]) * turboSize or 0
  local width = voice.isRecording and boomWidth or 0
  tone = {eq_a_freq = sounds.hzToFMODHz(100), eq_b_freq = sounds.hzToFMODHz(voice.isRecording and 3000 or 3200),
    eq_c_freq = sounds.hzToFMODHz(350), eq_d_freq = sounds.hzToFMODHz(1100), eq_c_reso = width, eq_d_reso = width,
    eq_a_gain = 0, eq_b_gain = 0, eq_c_gain = 0, eq_d_gain = 0, eq_e_gain = 0, onLoadGain = 1, offLoadGain = 1}
end

local function findColumn()
  local rpm = math.min(math.max(engine.outputRPM or 0, rpms[1]), rpms[#rpms])
  column = 1
  while column < #rpms - 1 and rpm > rpms[column + 1] do column = column + 1 end
  columnShare = (rpm - rpms[column]) / (rpms[column + 1] - rpms[column])
  load = exhaustPipe.getLoad()
end

local function read(name)
  local pulling, coasting = voice.pulling[name], voice.coasting[name]
  local full = pulling[column] + (pulling[column + 1] - pulling[column]) * columnShare
  local shut = coasting[column] + (coasting[column + 1] - coasting[column]) * columnShare
  return shut + (full - shut) * load
end

-- The game's tone controls, by the names it gives them.
function M.getTone()
  if voice.isRecording then
    tone.eq_a_gain, tone.eq_b_gain, tone.eq_e_gain = bassGain, -dullness, pulseGain
    for number, gain in ipairs(booms) do
      local frequency = exhaustPipe.getBoom(number)
      if frequency then tone[boomFrequency[number]] = sounds.hzToFMODHz(frequency) end
      tone[boomGain[number]] = frequency and gain or 0
    end
  else -- both free controls shape the sound itself, so the pipe's tones are heard in the firing pulses
    findColumn()
    for name, control in pairs(tones) do tone[control] = read(name) end
    tone.eq_b_gain = tone.eq_b_gain - dullness
    tone.eq_e_gain = pulseGain + exhaustPipe.getPulseBoom(booms)
  end
  return tone
end

-- dB below the loudness at the rev limit
local function getRevDrop()
  local revs = exhaustPipe.getScaledRPM(measuredLimit, lowestRevs)
  local drop = highRise * math.log10(measuredLimit / math.max(revs, bendRevs)) + lowRise * math.log10(bendRevs / math.min(revs, bendRevs))
  return revShare * drop
end

-- dB, the game's volume control for the whole exhaust.
function M.getGain()
  findColumn()
  local coasting = (1 - load) * math.min(math.max((engine.outputRPM or 0) - (engine.idleRPM or 0), 0) / coastRevs, 1)
  return read("level") - loss - getRevDrop() - coastDrop * coasting
end

return M
