-- SimpleTune: writes a table as JSON with its keys in alphabetical order and no spaces.
-- The game's own writer puts them in any order, which makes a build code longer.
-- Holds text, numbers, true/false and tables with text keys. Read it with jsonDecode.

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

return M
