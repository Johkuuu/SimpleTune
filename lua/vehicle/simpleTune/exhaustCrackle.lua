-- SimpleTune (vehicle side): pops and crackles in a straight pipe.
-- Responsibility: what burns in the open pipe when the throttle shuts: the game's own bang with the
-- sound of an open pipe, and the crackle after it.
--
-- With the throttle shut some fuel leaves the engine unburnt and catches fire in the hot pipe. No
-- catalyst burns it and no silencer hides it, so an engine crackles a little even if it never
-- does so with its own exhaust. The game's popping plays the same sound at even steps for as long
-- as the car's settings say. Here:
--   * a pop can only come when an exhaust valve opens, so the gaps are whole firing intervals
--   * the driver has lifted off: a shift or the rev limiter shuts the engine off too, but not for long
--   * the pipe has to be hot: more pops the harder and faster the engine ran just before
--   * they get rarer and quieter as the pipe cools, and no two are alike. They end for sure at the revs
--     where an engine's control unit lets it run on fuel again
--   * the game's recordings for this engine layout or the nearest one are used, without a silencer in them
-- How many and how loud the pops are is an estimate.

local M = {}

local upvalues = require("simpleTune/upvalues")
local exhaustPipe = require("simpleTune/exhaustPipe")

-- The game's own bang: a factor on the engine's, and the least for engines that have little or none:
-- with 0.8 a lift-off is just loud enough for the game to play it from about 5700 RPM on.
local bang = {factor = 1.5, least = 0.8, most = 2, turboShare = 0.85}
local quietestBang, loudestBang = 0.55, 1.2 -- each one is somewhere between these, times the engine's own volume

local folder = "event:>Vehicle>Afterfire>"
local layouts = {[5] = "i5_01", [6] = "i6_01", [8] = "v8_crossflow_01", [10] = "i5_01", [12] = "v12_01"} -- by cylinders, for engines whose own pops are general or silenced ones

local shutBelow, openFrom = 0.02, 0.3 -- engine load: throttle shut, throttle open again
local pedalUp, pedalDown = 0.03, 0.3 -- the car's throttle
local fullLoad = 0.5 -- engine load that heats the pipe as much as the revs allow, below it the heat falls with its square root
local coldRevs, hotRevs = 0.4, 0.9 -- of the rev limit: the revs under load that leave the pipe too cold and as hot as it gets
local cooling = 0.5 -- of the rev limit, how fast those revs are forgotten per second
local firstPop = {0.1, 0.25} -- seconds after the throttle shuts, the game's bang comes before
local popRate, fullRateRevs = 18, 0.7 -- pops per second at first from the hottest pipe, at this share of the rev limit
local fadeTime, longest, thinnest = 0.9, 2.6, 0.8 -- seconds until a third is left, seconds in all, pops per second that end it
local lowestRPM = 1500
local popVolume, loudestPop, typicalPop, popSpread = 2, 1.5, -1, 0.6 -- the last two: of the logarithm of the loudness
local multiFrom, flameFrom = 0.55, 0.9 -- loudness from which a pop is a burst of several, and shows a flame
local flames = {{61, -15}, {62, -10}, {63, -20}, {64, -8}, {65, -12}} -- the game's particles for a bang, and their speed

local engine
local isTurbo
local stock  -- {instant, sustained}: the engine's own popping
local game   -- the game's popping settings, nil if they can't be reached
local stockGame -- the values of it that are changed here
local samples -- {single, multi, shift}: the recordings for this engine layout
local eagerness = 1 -- a factor on the number of pops, from the engine's own popping
local isOpen = false
local heat, elapsed, untilPop = 0, nil, 0 -- 0 to 1; seconds since the throttle shut, nil without a crackle; seconds
local workedAt = 0 -- share of the rev limit, the highest revs under load of the last moments
local isPedalDown = false -- since the last crackle

function M.init(device, hasTurbo)
  engine, isTurbo, isOpen = nil, hasTurbo, false
  stock = {instant = device.instantAfterFireCoef or 0, sustained = device.sustainedAfterFireCoef or 0}
  if device.requiredEnergyType == "diesel" then return end -- burns with a lot of air left over: nothing to pop
  game = upvalues.find(device.thermals.reset, "afterFire")
  local own = type(game) == "table" and tostring(game.instantAudioSample):match("^event:>Vehicle>Afterfire>([%w_]+)>single$")
  local layout = folder .. (own or layouts[math.floor(exhaustPipe.getCylinders() + 0.5)] or "i4_01") .. ">"
  samples = {single = layout .. "single", multi = layout .. "multi", shift = layout .. "shift"}
  stockGame = type(game) == "table" and {instantAudioSample = game.instantAudioSample, shiftAudioSample = game.shiftAudioSample,
    instantVolumeCoef = game.instantVolumeCoef, shiftVolumeCoef = game.shiftVolumeCoef} or nil
  eagerness = math.min(math.max(0.6 + 0.8 * stock.sustained, 0.6), 1.6)
  engine = device
end

-- revLimiter.lua puts the engine's popping back to stock every time the settings are applied. This runs after it.
function M.apply(isStraight)
  if not engine then return end
  isOpen, elapsed = isStraight, nil
  if stockGame then
    for name, value in pairs(stockGame) do game[name] = value end
    if isOpen then game.instantAudioSample, game.shiftAudioSample = samples.multi, samples.shift end
  end
  if not isOpen then
    engine.instantAfterFireCoef, engine.sustainedAfterFireCoef = stock.instant, stock.sustained
    return
  end
  local share = isTurbo and bang.turboShare or 1
  local instant = math.max(stock.instant * bang.factor * share, bang.least * share)
  engine.instantAfterFireCoef = math.max(stock.instant, math.min(instant, bang.most))
  engine.sustainedAfterFireCoef = 0 -- the crackle takes its place
end

-- A random number around 0 that is rarely far from it.
local function getSpread()
  return math.sqrt(-2 * math.log(1 - math.random())) * math.cos(2 * math.pi * math.random())
end

local function pop(pipeEnds, fade)
  local pipeEnd = pipeEnds[math.random(#pipeEnds)]
  if not pipeEnd or obj:inWater(pipeEnd.finish) then return end
  local loudness = math.min(math.exp(typicalPop + popSpread * getSpread()), loudestPop) * (0.5 + 0.5 * fade)
  obj:playSFXOnceCT(loudness > multiFrom and samples.multi or samples.single, pipeEnd.finish, popVolume * loudness * pipeEnd.afterFireAudioCoef,
    0.92 + 0.16 * math.random(), 1 - pipeEnd.afterFireMufflingCoef + 0.15 * math.random(), 0)
  if loudness < flameFrom or (pipeEnd.afterFireVisualCoef or 1) <= 0 then return end
  for _, flame in ipairs(flames) do obj:addParticleByNodesRelative(pipeEnd.finish, pipeEnd.start, flame[2], flame[1], 0, 1) end
end

local function crackle(dt, pipeEnds, load, revs)
  elapsed, untilPop = elapsed + dt, untilPop - dt
  if load > openFrom or elapsed > longest or (engine.outputRPM or 0) < lowestRPM then
    elapsed = nil
    return
  end
  if untilPop > 0 then return end
  local fade = math.exp(-elapsed / fadeTime) * heat
  local rate = popRate * eagerness * fade * math.min(revs / fullRateRevs, 1.2)
  if rate < thinnest then
    elapsed = nil
    return
  end
  if #pipeEnds > 0 then pop(pipeEnds, fade) end
  local interval = 120 / math.max(engine.outputRPM * exhaustPipe.getCylinders(), 1) -- seconds between two exhaust strokes
  untilPop = math.max(math.floor(-math.log(1 - math.random()) / rate / interval + 0.5), 1) * interval
end

-- Call every frame.
function M.update(dt, pipeEnds)
  if not engine or not isOpen then return end
  local load, revs = engine.instantEngineLoad or 0, exhaustPipe.getLimitShare()
  local throttle = electrics.values[engine.electricsThrottleName or "throttle"] or 0
  workedAt = math.max(workedAt - cooling * dt, math.min(revs, 1) * math.sqrt(math.min(math.max(load / fullLoad, 0), 1)))
  if throttle > pedalDown then
    isPedalDown = true
  elseif isPedalDown and throttle < pedalUp and load < shutBelow then
    isPedalDown = false
    heat = math.min(math.max((workedAt - coldRevs) / (hotRevs - coldRevs), 0), 1)
    if heat > 0 then elapsed, untilPop = 0, firstPop[1] + (firstPop[2] - firstPop[1]) * math.random() end
  end
  if stockGame then
    local share = quietestBang + (loudestBang - quietestBang) * math.random()
    game.instantVolumeCoef, game.shiftVolumeCoef = stockGame.instantVolumeCoef * share, stockGame.shiftVolumeCoef * share
  end
  if elapsed then crackle(dt, pipeEnds, load, revs) end
end

return M
