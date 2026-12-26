-- SimpleTune (vehicle side): the tone of a straight pipe that plays the car's own sound.
-- Responsibility: work out the tone controls and the loudness of the open pipe from the engine's
-- revs and load, for sounds that have no voice of their own (exhaustVoices.lua): diesels, old
-- flathead engines and the sounds of other mods. exhaustSound.lua sends them to the game.
--
-- The curves are measurements on a real engine (link in the README), turned into the game's
-- controls: a 1.5 l four cylinder petrol engine with an open pipe and with its silencers, heard 0.5 m
-- from the tip:
--   * the silencers take about 8 dB away at 1000 RPM and 8.3 dB more for every tenfold revs,
--     so an open pipe gains the most at high revs
--   * they take about 8 dB more from the high tones than from the whole. The open pipe's
--     share of high tones is steady up to 2000 RPM and grows by 16.5 dB per tenfold revs above
--   * from 60 % load up the loudness hardly changes
-- What is not measured: the game's own silencers are 4 to 6 dB quieter than an open pipe where
-- the measurement found 10 to 13 dB, so every amount is taken at 0.45 of the real one. The measured
-- engine's rev limit is taken as 5500 RPM and every engine's revs are scaled to it. The share of the
-- rasp without load, the drop when coasting, the pulses and the size of the boom are estimates.

local M = {}

local exhaustPipe = require("simpleTune/exhaustPipe")

local gameScale = 0.45 -- dB in the game for one dB measured
local measuredLimit, lowestRevs = 5500, 500 -- RPM of the measured engine
local silencerLoss, lossPerTenfold = 8, 8.3 -- dB at 1000 RPM, and more for every tenfold revs
local highLoss, highPerTenfold, highFrom = 8, 16.5, 2000 -- dB more for the high tones, growing from this RPM on
local unloadedRasp = 0.3 -- share of the rasp that is left without load
local loadRise = 1 -- dB quieter at light load than at full load
local coastDrop, coastLoad = 1.5, 0.3 -- dB quieter still with the throttle shut, fading in below this load
local coastRevs = 0.15 -- of the rev range above idle: from here on up an engine without load is coasting, not idling
local booms, boomWidth = {5, 3}, 0.3 -- dB, the pipe's two tones nearest to cruising revs, and the game's measure of their width
local highestGain = 12 -- dB, no tone control ends up higher than this

-- bass in dB on top of the engine's own tone, rasp as a share of the measured petrol engine's
local tones = {gasoline = {bass = 2.5, rasp = 1}, diesel = {bass = 3, rasp = 0.25}}

local stock      -- the tone settings the engine came with
local fuel       -- its row of the table above
local raspShare = 1
local slots = {} -- the free tone controls, each {freq, gain, reso: the game's names}
local tone = {}  -- what getTone returns, reused every frame

-- turboRasp: how much of the rasp a turbine lets through, 1 without a turbo
function M.init(device, params, turboRasp)
  raspShare = turboRasp
  fuel = tones[device.requiredEnergyType] or tones.gasoline
  stock = {eq_a_gain = params.eq_a_gain, eq_b_gain = params.eq_b_gain, eq_e_gain = params.eq_e_gain}
  slots = {}
  for _, letter in ipairs({"c", "d"}) do
    local slot = {freq = "eq_" .. letter .. "_freq", gain = "eq_" .. letter .. "_gain", reso = "eq_" .. letter .. "_reso"}
    stock[slot.freq], stock[slot.gain], stock[slot.reso] = params[slot.freq], params[slot.gain], params[slot.reso]
    if stock[slot.gain] == 0 and #slots < #booms then table.insert(slots, slot) end
  end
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
  local cylinders = exhaustPipe.getCylinders()
  return cylinders <= 4 and 3 or cylinders <= 6 and 2 or 1
end

local function raise(value, gain)
  return math.max(value, math.min(value + gain, highestGain))
end

-- Never duller than the exhaust that is fitted.
function M.getTone()
  local load, revs = exhaustPipe.getLoad(), exhaustPipe.getRevs()
  local rasp = getHighTones(exhaustPipe.getScaledRPM(measuredLimit, lowestRevs)) * fuel.rasp * raspShare * (unloadedRasp + (1 - unloadedRasp) * load)
  tone.eq_a_gain = raise(stock.eq_a_gain, fuel.bass)
  tone.eq_b_gain = raise(stock.eq_b_gain, rasp)
  -- An engine whose own tone needs both tone controls has none free for the pipe. Its firing pulses
  -- are raised instead while they pass a tone of the pipe.
  local pulseBoom = #slots == 0 and exhaustPipe.getPulseBoom(booms) or 0
  tone.eq_e_gain = raise(stock.eq_e_gain, getPulseGain() * (1.5 - revs) + pulseBoom)
  for i, slot in ipairs(slots) do
    local boom = exhaustPipe.getBoom(i)
    tone[slot.freq] = boom and sounds.hzToFMODHz(boom) or stock[slot.freq]
    tone[slot.gain], tone[slot.reso] = boom and booms[i] or stock[slot.gain], boom and boomWidth or stock[slot.reso]
  end
  return tone
end

-- dB that the pipe is louder than a silenced one at full load at the rev limit, without a turbo.
function M.getTopGain()
  return getPipeGain(measuredLimit)
end

-- dB, 0 at full load at the rev limit
function M.getLoudness()
  local load = exhaustPipe.getLoad()
  local coasting = math.max(1 - load / coastLoad, 0) * math.min(exhaustPipe.getRevs() / coastRevs, 1)
  local quieter = loadRise * (1 - load) + coastDrop * coasting
  return getPipeGain(exhaustPipe.getScaledRPM(measuredLimit, lowestRevs)) - getPipeGain(measuredLimit) - quieter
end

return M
