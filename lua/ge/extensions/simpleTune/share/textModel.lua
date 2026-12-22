-- SimpleTune: guesses the next bit of a text from what came before it, for textCodec.lua.
-- The better the guess, the shorter the build code.
--
-- Several contexts (the last 0 to 6 bytes, the current word) each remember how often a 1
-- followed them. A small mixer, which learns as it goes, weighs their guesses.
--
-- FROZEN: the player who reads a code has to make exactly the same guesses as the one who
-- made it. Changing any number here breaks every code already shared, so a change needs a
-- new code version (see buildCode.lua). Everything is whole-number arithmetic, because
-- math.exp and the like can differ in the last digit from one PC to the next.

local M = {}

local bit = require("bit")
local ffi = require("ffi")

local rightShift, band = bit.rshift, bit.band
local floor = math.floor

local contextLengths = {1, 2, 3, 4, 6} -- in bytes; no context and the current word are added to these
local contextCount = #contextLengths + 2
local longestContext = 6
local slotCount = 2 ^ 18 -- per context
local hashPrime = 16777213 -- small enough that hash * hashFactor stays exact
local hashFactor = 271
local evenChance = 32768 -- of 65536
local countLimit = 60 -- how settled a guess can get
local learningRate = 14
local firstWeight = 22000 -- 65536 is 1

-- A guess is a chance from 0 to 4095. The mixer adds guesses up in another form, from
-- -2047 to 2047, where the sure ones weigh more. toChance and toScore convert them.
local curve = {1, 2, 3, 6, 10, 16, 27, 45, 73, 120, 194, 310, 488, 747, 1101, 1546, 2047, 2549, 2994, 3348, 3607, 3785,
  3901, 3975, 4022, 4050, 4068, 4079, 4085, 4089, 4092, 4093, 4094}
local toChance, toScore = {}, {}

for score = -2047, 2047 do
  local step, rest = floor(score / 128) + 17, score % 128
  toChance[score] = floor((curve[step] * (128 - rest) + curve[step + 1] * rest + 64) / 128)
end
do
  local nextChance = 0
  for score = -2047, 2047 do
    for chance = nextChance, toChance[score] do toScore[chance] = score end
    nextChance = math.max(nextChance, toChance[score] + 1)
  end
  for chance = nextChance, 4095 do toScore[chance] = 2047 end
end

local function isWordByte(byte)
  return byte >= 97 and byte <= 122 or byte >= 65 and byte <= 90 or byte >= 48 and byte <= 57
end

-- Returns two functions: guess() gives the chance (1 to 4095, of 4096) that the next bit is
-- a 1, and learn(bit) tells the model what it was. Always call them in turn.
function M.new()
  -- chances: from 0 to 65535, stored minus evenChance, so that new memory (all zero) is ready
  -- for use. Filling it by hand would take most of the time.
  local chances, counts, contexts, slots, scores = {}, {}, {}, {}, {}
  for i = 1, contextCount do
    chances[i], counts[i] = ffi.new("int16_t[?]", slotCount), ffi.new("uint8_t[?]", slotCount)
    contexts[i], slots[i], scores[i] = 0, 0, 0
  end
  local history = {} -- the last bytes, the newest first
  for i = 1, longestContext do history[i] = 0 end
  local mixers = {} -- one set of weights for each beginning of a byte
  for i = 1, 255 do
    mixers[i] = {}
    for j = 1, contextCount do mixers[i][j] = firstWeight end
  end
  local partial, word, chance = 1, 0, 2048 -- partial: the bits of the current byte behind a leading 1

  local function guess()
    local sum, weights = 0, mixers[partial]
    for i = 1, contextCount do
      local slot = (contexts[i] * hashFactor + partial * 40503) % hashPrime % slotCount
      local score = toScore[rightShift(chances[i][slot] + evenChance, 4)]
      slots[i], scores[i] = slot, score
      sum = sum + score * weights[i]
    end
    local score = math.min(math.max(floor(sum / 65536), -2047), 2047)
    chance = math.min(math.max(toChance[score], 1), 4095)
    return chance
  end

  local function endByte(byte)
    for i = longestContext, 2, -1 do history[i] = history[i - 1] end
    history[1] = byte
    word = isWordByte(byte) and (word * hashFactor + byte) % hashPrime or 0
    for i, length in ipairs(contextLengths) do
      local hash = length
      for j = 1, length do hash = (hash * hashFactor + history[j] + 1) % hashPrime end
      contexts[i + 1] = hash
    end
    contexts[contextCount] = (word * 31 + byte + 7) % hashPrime
  end

  local function learn(value)
    local mistake, weights = (value * 4096 - chance) * learningRate, mixers[partial]
    local target = value * 65535
    for i = 1, contextCount do
      weights[i] = weights[i] + floor((scores[i] * mistake + 32768) / 65536)
      local slot = slots[i]
      local old, count = chances[i][slot] + evenChance, counts[i][slot]
      chances[i][slot] = old - evenChance + floor((target - old) * 2 / (2 * count + 3))
      if count < countLimit then counts[i][slot] = count + 1 end
    end
    partial = partial * 2 + value
    if partial >= 256 then
      endByte(band(partial, 255))
      partial = 1
    end
  end

  return guess, learn
end

return M
