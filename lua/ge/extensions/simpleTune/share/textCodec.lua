-- SimpleTune: packs a text into as few bytes as possible, and back (an arithmetic coder).
-- What makes it small is in textModel.lua. The text must not hold a zero byte, as that
-- marks its end. Part of the build code format, so the same freeze applies here.

local M = {}

local bit = require("bit")
local primer = require("simpleTune/share/primer")
local textModel = require("simpleTune/share/textModel")

local rightShift, band = bit.rshift, bit.band
local floor = math.floor

local topByte = 2 ^ 24
local rangeEnd = 2 ^ 32 - 1

-- A model that has already read the primer, so that it knows the usual words of a build.
local function newModel()
  local guess, learn = textModel.new()
  for i = 1, #primer do
    local byte = primer:byte(i)
    for position = 7, 0, -1 do
      guess()
      learn(band(rightShift(byte, position), 1))
    end
  end
  return guess, learn
end

-- The range from low to high is split by the chance of a 1, and the bit picks its half.
local function split(low, high, chance)
  return low + floor((high - low) / 4096) * chance
end

function M.pack(text)
  local guess, learn = newModel()
  local low, high, bytes = 0, rangeEnd, {}
  for i = 1, #text + 1 do
    local byte = text:byte(i) or 0
    for position = 7, 0, -1 do
      local value = band(rightShift(byte, position), 1)
      local middle = split(low, high, guess())
      if value == 1 then high = middle else low = middle + 1 end
      learn(value)
      while floor(low / topByte) == floor(high / topByte) do -- this byte can't change any more
        table.insert(bytes, string.char(floor(low / topByte)))
        low, high = low % topByte * 256, high % topByte * 256 + 255
      end
    end
  end
  table.insert(bytes, string.char(floor(low / topByte) + 1)) -- any number inside the last range
  return table.concat(bytes)
end

-- Returns nil if the bytes hold no text, or one longer than maxLength, and how many
-- letters were read until then.
function M.unpack(bytes, maxLength)
  local guess, learn = newModel()
  local low, high, number, position = 0, rangeEnd, 0, 0
  local function readByte()
    position = position + 1
    return bytes:byte(position) or 0
  end
  for _ = 1, 4 do number = number * 256 + readByte() end

  local text = {}
  while #text <= maxLength and position <= #bytes + 4 do
    local byte = 0
    for _ = 1, 8 do
      local middle = split(low, high, guess())
      local value = number <= middle and 1 or 0
      if value == 1 then high = middle else low = middle + 1 end
      learn(value)
      byte = byte * 2 + value
      while floor(low / topByte) == floor(high / topByte) do
        low, high = low % topByte * 256, high % topByte * 256 + 255
        number = number % topByte * 256 + readByte()
      end
    end
    if byte == 0 then return table.concat(text) end
    table.insert(text, string.char(byte))
  end
  return nil, #text
end

return M
