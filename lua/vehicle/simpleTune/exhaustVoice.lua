-- SimpleTune (vehicle side): which sound a straight pipe plays.
-- Responsibility: find the voice (exhaustVoices.lua) for this engine, let the game play it in place
-- of the car's own exhaust sound, and put that back.
--
-- An engine whose sound has no voice keeps its own, see exhaustTone.lua.

local M = {}

local voices = require("simpleTune/exhaustVoices")

local engine, file, stock

local function getPeakTorque(device)
  local peak = 0
  for _, torque in pairs(device.torqueCurve or {}) do
    if type(torque) == "number" then peak = math.max(peak, torque) end
  end
  return peak
end

-- Returns the voice, nil if there is none for this engine or this version of the game doesn't have its sound.
function M.init(device)
  engine = device
  local config = device.soundConfiguration.exhaust
  stock = {file = config.blendFile, onLoadGain = config.params.onLoadGain or 1, offLoadGain = config.params.offLoadGain or 1,
    quietestLoad = device.soundMinLoadMixExhaust, loudestLoad = device.soundMaxLoadMixExhaust}
  local voice
  voice, file = voices.find(config.blendFile, getPeakTorque(device))
  if voice and not FS:fileExists(file) then
    log("W", "simpleTune", "The game has no exhaust sound " .. file)
    return nil
  end
  return voice
end

-- The game keeps the sound's number, so the old sound stops when the new one starts. Everything
-- else about the sound has to be sent again afterwards.
local function play(newFile, offLoadGain, onLoadGain, pipeEnds)
  if engine.soundConfiguration.exhaust.blendFile == newFile then return end
  local nodePairs = {}
  for _, pipeEnd in ipairs(pipeEnds) do table.insert(nodePairs, {pipeEnd.start, pipeEnd.finish}) end
  if #nodePairs == 0 then nodePairs[1] = {engine.engineNodeID, engine.engineNodeID} end
  engine:initExhaustSound(engine.engineSoundIDExhaust, newFile, nodePairs, offLoadGain, onLoadGain, "exhaust")
end

-- Petrol engines never play the full load part of their sound: most stop at 50 to 85 %. A voice goes from one end to the other.
function M.start(pipeEnds)
  engine.soundMinLoadMixExhaust, engine.soundMaxLoadMixExhaust = 0, 1
  play(file, 1, 1, pipeEnds)
end

function M.stop(pipeEnds)
  engine.soundMinLoadMixExhaust, engine.soundMaxLoadMixExhaust = stock.quietestLoad, stock.loudestLoad
  play(stock.file, stock.offLoadGain, stock.onLoadGain, pipeEnds)
end

return M
