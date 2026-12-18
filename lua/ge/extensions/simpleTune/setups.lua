-- SimpleTune: the player's saved setups.
-- Responsibility: keep the list of named setups in a JSON file.

local M = {}

local logTag = "simpleTune"
local setupsFile = "/settings/simpleTune/setups.json"
local backupFile = "/settings/simpleTune/setups_unreadable.json"

local setups -- sorted list of {name, engine, settings, build}, see tuner.lua and builds.lua.
             -- Setups from before version 0.8.0 have no build.

local function load()
  setups = {}
  if not FS:fileExists(setupsFile) then return end
  local ok, data = pcall(jsonReadFile, setupsFile)
  if not ok or type(data) ~= "table" then
    -- The next save would overwrite the file, so keep a copy for the player.
    local copied = pcall(function() FS:copyFile(setupsFile, backupFile) end)
    log("W", logTag, "Could not read the saved setups" .. (copied and ". A copy was kept as " .. backupFile or ""))
    return
  end
  for _, setup in ipairs(data) do
    if type(setup) == "table" and type(setup.name) == "string" and type(setup.settings) == "table" then
      if type(setup.build) ~= "table" then setup.build = nil end -- edited by hand or damaged
      table.insert(setups, setup)
    end
  end
end

local function store()
  table.sort(setups, function(a, b) return a.name:lower() < b.name:lower() end)
  -- Written to a temporary file first, so that a crash can't leave half a file.
  local ok, saved = pcall(jsonWriteFile, setupsFile, setups, true, nil, true)
  if ok and saved then return true end
  log("E", logTag, "Could not save the setups")
  return false
end

local function getAll()
  if not setups then load() end
  return setups
end

local function find(name)
  for i, setup in ipairs(getAll()) do
    if setup.name:lower() == name:lower() then return i end
  end
end

-- build can be nil. Replaces a setup with the same name. Returns false if the file can't be written.
local function save(name, engineName, settings, build)
  local setup = {name = name, engine = engineName, settings = deepcopy(settings), build = build}
  local index = find(name)
  if index then setups[index] = setup else table.insert(setups, setup) end
  return store()
end

local function remove(name)
  local index = find(name)
  if not index then return end
  table.remove(setups, index)
  store()
end

M.getAll = getAll
M.exists = function(name) return find(name) ~= nil end
M.save = save
M.remove = remove

return M
