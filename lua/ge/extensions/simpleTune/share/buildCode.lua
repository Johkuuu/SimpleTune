-- SimpleTune: turns a saved build into a short text code and back, so that players can
-- share builds in a chat or on a forum.
--
-- Code: "ST1-" and the bytes below as base64. Its letters survive chats and forums, and
-- anything else between them (line breaks, quote marks) is skipped when it is read.
--   2 bytes  length of the packed text
--   4 bytes  checksum of the text, so that a damaged code is never used
--   the rest the build as JSON (plainBuild.lua), packed by textCodec.lua
--
-- The digit is the version of all this. When the packing changes, raise it: this version
-- then tells the player to update instead of reading nonsense.

local M = {}

local mime = require("mime")
local plainBuild = require("simpleTune/share/plainBuild")
local sortedJson = require("simpleTune/share/sortedJson")
local textCodec = require("simpleTune/share/textCodec")

local logTag = "simpleTune"
local codeVersion = 1
local headerLength = 6 -- bytes, exactly 8 letters
local maxBytes = 2 ^ 16 - 1
local maxText = 32 * 1024 -- a big build is about 10 KB
-- What every try may read, also after damaged codes have used up maxText. So all tries together read
-- at most 96 KB: maxText with the first one and this with each of the other four.
local sureText = 16 * 1024
local mostTables = 100 -- a build has fewer than 40
local maxTries = 5 -- how many times "ST1-" is looked for in one text
-- The most clipboard text that is looked at. The longest code there can be has 87 388
-- letters, so this leaves room for a long message around it.
local maxClipboard = 256 * 1024

local noCode = "There is no build code on the clipboard. Copy the whole code first. It starts with ST1-."
local otherVersion = "This build code was made with another version of SimpleTune. Update SimpleTune to use it."
local damaged = "This build code is damaged or not complete. Copy the whole code and try again."
local tooMuch = "There is too much text on the clipboard to look for a build code in it. Copy only the code. It starts with ST1-."

local function toBytes(number, count)
  local bytes = {}
  for i = count, 1, -1 do
    bytes[i] = string.char(number % 256)
    number = math.floor(number / 256)
  end
  return table.concat(bytes)
end

local function toNumber(bytes)
  local number = 0
  for i = 1, #bytes do number = number * 256 + bytes:byte(i) end
  return number
end

local function getChecksum(text)
  local sum = 1
  for i = 1, #text do sum = (sum * 31 + text:byte(i)) % 4294967291 end -- the biggest prime below 2^32
  return sum
end

local function encode(setup)
  local plain = plainBuild.reduce(setup)
  if not plain then error("it has no build, only a tune", 0) end
  local text = sortedJson.encode(plain)
  if #text > maxText then error("the build is too big for a code") end
  local packed = textCodec.pack(text)
  if #packed > maxBytes then error("the build is too big for a code") end
  local bytes = toBytes(#packed, 2) .. toBytes(getChecksum(text), 4) .. packed
  return "ST" .. codeVersion .. "-" .. mime.b64(bytes):gsub("=", "")
end

-- letters: base64 without anything else in it.
local function toBinary(letters)
  return mime.unb64(letters .. ("="):rep(-#letters % 4)) or ""
end

-- text: starts right behind the "ST1-". budget: {left}, what is left of maxText, see sureText.
-- Unpacking takes time, so there has to be an end to it. Returns the setup, nil if there is no whole code.
local function decode(text, budget)
  -- A code can stand in the middle of a message: its own length says where it ends.
  local longest = math.ceil((headerLength + maxBytes) * 4 / 3)
  local letters = text:sub(1, longest * 2):gsub("[^%w+/]", "")
  local header = toBinary(letters:sub(1, headerLength * 4 / 3))
  if #header < headerLength then return nil end
  local length = headerLength + toNumber(header:sub(1, 2))
  local bytes = toBinary(letters:sub(1, math.ceil(length * 4 / 3)))
  if #bytes < length then return nil end
  local content, read = textCodec.unpack(bytes:sub(headerLength + 1, length), math.max(budget.left, sureText))
  budget.left = budget.left - (content and #content or read)
  if not content or getChecksum(content) ~= toNumber(header:sub(3, 6)) then return nil end
  if not sortedJson.isOwn(content, mostTables) then return nil end
  return plainBuild.restore(jsonDecode(content))
end

-- The message around a code can have something like "ST1-" of its own, so each one is
-- tried. Returns the setup, or nil and a message for the player.
local function find(text)
  local problem, position = noCode, 1
  local budget = {left = maxText}
  for _ = 1, maxTries do
    local _, last, version = text:find("ST(%d+)%-", position)
    if not last then break end
    if tonumber(version) == codeVersion then
      local ok, setup = pcall(decode, text:sub(last + 1), budget)
      if ok and setup then return setup end
      if not ok then log("W", logTag, "Could not read a build code: " .. tostring(setup)) end
      problem = damaged
    elseif problem == noCode then
      problem = otherVersion
    end
    position = last + 1
  end
  return nil, problem
end

-- setup: a saved setup with a build. Returns nil if no code could be made of it.
function M.fromSetup(setup)
  local ok, code = pcall(encode, setup)
  if ok then return code end
  log("E", logTag, "Could not make a build code: " .. tostring(code))
  return nil
end

-- Returns a setup that is ready to be saved, or nil and a message for the player.
function M.toSetup(text)
  if type(text) ~= "string" then return nil, noCode end
  -- Before anything reads the text: searching and cutting a clipboard of many megabytes
  -- would make the game stand still.
  if #text > maxClipboard then return nil, tooMuch end
  return find(text)
end

return M
