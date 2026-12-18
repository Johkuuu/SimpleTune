-- SimpleTune: the player's settings for the mod itself.
-- Responsibility: keep the Settings page's choices in a JSON file.

-- File: {schemaVersion, values = {key = text}}. Only text values are kept; the module
-- that owns a key checks what it reads.

local M = {}

local schemaVersion = 1
local logTag = "simpleTune"
local settingsFile = "/settings/simpleTune/settings.json"
local longestValue = 64 -- anything longer is not a setting of this mod

local values -- key -> text

local function load()
  values = {}
  if not FS:fileExists(settingsFile) then return end
  local ok, data = pcall(jsonReadFile, settingsFile)
  if not ok or type(data) ~= "table" or type(data.values) ~= "table" then
    log("W", logTag, "Could not read the settings, so the defaults are used")
    return
  end
  for key, value in pairs(data.values) do
    if type(key) == "string" and type(value) == "string" and #value <= longestValue then values[key] = value end
  end
end

-- Returns the saved text, or nil if there is none.
local function get(key)
  if not values then load() end
  return values[key]
end

-- value: text, or nil to remove the key. Returns false if the file can't be written;
-- the new value is used anyway until the game is restarted.
local function set(key, value)
  if not values then load() end
  if values[key] == value then return true end
  values[key] = value
  local ok, saved = pcall(jsonWriteFile, settingsFile, {schemaVersion = schemaVersion, values = values}, true, nil, true)
  if ok and saved then return true end
  log("E", logTag, "Could not save the settings")
  return false
end

M.get = get
M.set = set

return M
