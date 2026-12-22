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

local noCode = "There is no build code on the clipboard. Copy the whole code first, it starts with \"ST1-\"."
local damaged = "This build code is damaged or not complete. Copy the whole code and try again."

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

-- Returns nil if the build is too big for a code.
local function encode(setup)
  local text = sortedJson.encode(plainBuild.reduce(setup))
  if #text > maxText then return nil end
  local packed = textCodec.pack(text)
  if #packed > maxBytes then return nil end
  local bytes = toBytes(#packed, 2) .. toBytes(getChecksum(text), 4) .. packed
  return "ST" .. codeVersion .. "-" .. mime.b64(bytes):gsub("=", "")
end

-- letters: base64 without anything else in it.
local function toBinary(letters)
  return mime.unb64(letters .. ("="):rep(-#letters % 4)) or ""
end

-- Returns the setup, or nil and a message for the player.
local function decode(text)
  local version, rest = text:match("ST(%d+)%-(.*)")
  if not version then return nil, noCode end
  if tonumber(version) ~= codeVersion then
    return nil, "This build code was made with another version of SimpleTune. Update SimpleTune to use it."
  end
  -- A code can stand in the middle of a message: its own length says where it ends.
  local longest = math.ceil((headerLength + maxBytes) * 4 / 3)
  local letters = rest:sub(1, longest * 2):gsub("[^%w+/]", "")
  local header = toBinary(letters:sub(1, headerLength * 4 / 3))
  if #header < headerLength then return nil, damaged end
  local length = headerLength + toNumber(header:sub(1, 2))
  local bytes = toBinary(letters:sub(1, math.ceil(length * 4 / 3)))
  if #bytes < length then return nil, damaged end
  local content = textCodec.unpack(bytes:sub(headerLength + 1, length), maxText)
  if not content or getChecksum(content) ~= toNumber(header:sub(3, 6)) then return nil, damaged end
  local setup = plainBuild.restore(jsonDecode(content))
  if not setup then return nil, damaged end
  return setup
end

-- setup: a saved setup with a build. Returns nil if no code could be made of it.
function M.fromSetup(setup)
  local ok, code = pcall(encode, setup)
  if ok then return code end
  log("E", logTag, "Could not make a build code: " .. tostring(code))
end

-- Returns a setup that is ready to be saved, or nil and a message for the player.
function M.toSetup(text)
  if type(text) ~= "string" then return nil, noCode end
  local ok, setup, message = pcall(decode, text)
  if ok then return setup, message end
  log("W", logTag, "Could not read a build code: " .. tostring(setup))
  return nil, damaged
end

return M
