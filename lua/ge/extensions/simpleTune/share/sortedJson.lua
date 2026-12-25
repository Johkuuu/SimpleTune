-- SimpleTune: writes a table as JSON with its keys in alphabetical order and no spaces, and reads it back.
-- The game's own writer puts them in any order, which makes a build code longer.
-- Holds text, numbers, true/false and tables with text keys.

local M = {}

local function quote(text)
  return '"' .. text:gsub('[%c"\\]', function(char) return string.format("\\u%04x", char:byte()) end) .. '"'
end

function M.encode(value)
  if type(value) == "string" then return quote(value) end
  if type(value) == "number" then return string.format("%.6g", value) end -- a slider's last digits are noise
  if type(value) ~= "table" then return tostring(value == true) end
  local keys, fields = {}, {}
  for key in pairs(value) do table.insert(keys, key) end
  table.sort(keys)
  for i, key in ipairs(keys) do fields[i] = quote(key) .. ":" .. M.encode(value[key]) end
  return "{" .. table.concat(fields, ",") .. "}"
end

-- True if text looks like something this file has written, with no more than mostTables tables in it. Then
-- they can't be nested any deeper either, whatever the reader takes. quote() leaves no quote mark inside a
-- text, so everything outside the quote marks is the structure. Nothing else has a place there, and what
-- could hide a table from the count (an escaped quote mark, a comment, another kind of quote) is refused.
local function isOwn(text, mostTables)
  if text:find('\\"', 1, true) then return false end
  local structure = text:gsub('"[^"]*"', "")
  local _, tables = structure:gsub("[%[{]", "")
  return tables <= mostTables and not structure:find("[^%w%.%+%-:,{}%[%]]")
end

local function unquote(hex)
  local char = string.char(tonumber(hex, 16))
  return (char == '"' or char == "\\") and "\\" .. char or " "
end

-- Reads what encode has written, also if it comes from a stranger. Returns nil for anything else.
function M.decode(text, mostTables)
  if not isOwn(text, mostTables) then return nil end
  -- The game's reader takes "\u0022" for the letters u0022 (0.41), but it knows the short forms.
  return jsonDecode((text:gsub("\\u00(%x%x)", unquote)))
end

return M
