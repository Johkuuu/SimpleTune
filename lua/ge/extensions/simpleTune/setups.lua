-- SimpleTune: the player's saved setups.
-- Responsibility: keep the list of named setups in a JSON file.

-- File: {schemaVersion, setups = {...}}. Before version 0.18.2 it was the bare list.

local M = {}

local setupCheck = require("simpleTune/setupCheck")

local schemaVersion = 1 -- raise this when a setup's layout changes in a way older versions can't read
local logTag = "simpleTune"
local setupsFile = "/settings/simpleTune/setups.json"
local backupName = "/settings/simpleTune/setups_backup_%s.json" -- with the date and time, so none is overwritten

local setups -- sorted list of {name, engine, settings, build}, see tuner.lua and builds.lua.
             -- Setups from before version 0.8.0 have no build.
local needsBackup = false -- the file holds something the list doesn't, so copy it before the next save

-- Copies the setups file aside for the player. Returns the copy's name, nil if it failed.
local function keepCopy()
  local backupFile = string.format(backupName, os.date("%Y%m%d_%H%M%S"))
  local ok, copied = pcall(function() return FS:copyFile(setupsFile, backupFile) end)
  if ok and copied ~= false and FS:fileExists(backupFile) then return backupFile end
  log("W", logTag, "Could not keep a copy of the saved setups as " .. backupFile)
end

local function load()
  setups, needsBackup = {}, false
  if not FS:fileExists(setupsFile) then return end
  local ok, data = pcall(jsonReadFile, setupsFile)
  if not ok or type(data) ~= "table" then
    -- The next save would overwrite the file, so keep a copy for the player.
    local backupFile = keepCopy()
    log("W", logTag, "Could not read the saved setups" .. (backupFile and ". A copy was kept as " .. backupFile or ""))
    return
  end
  if (tonumber(data.schemaVersion) or 0) > schemaVersion then
    log("W", logTag, "The saved setups come from a newer SimpleTune. Some of their details may not be used")
    needsBackup = true -- saving writes the older layout
  end
  for _, saved in ipairs(type(data.setups) == "table" and data.setups or data) do
    local setup, lostBuild = setupCheck.clean(saved)
    if not setup then
      log("W", logTag, "Skipping a saved setup that can't be read")
      needsBackup = true
    else
      if lostBuild then
        log("W", logTag, "The setup '" .. setup.name .. "' has a damaged build, so only its tune is kept")
        needsBackup = true
      end
      table.insert(setups, setup)
    end
  end
end

-- Takes over the new list only if it could be written, so that the game never
-- shows something the file doesn't have.
local function store(newSetups)
  if needsBackup then
    -- The save would drop what could not be read, so the player gets a copy first.
    local backupFile = keepCopy()
    if backupFile then log("I", logTag, "Kept a copy of the saved setups as " .. backupFile) end
    needsBackup = false
  end
  table.sort(newSetups, function(a, b) return a.name:lower() < b.name:lower() end)
  -- Written to a temporary file first, so that a crash can't leave half a file.
  local data = {schemaVersion = schemaVersion, setups = newSetups}
  local ok, saved = pcall(jsonWriteFile, setupsFile, data, true, nil, true)
  if ok and saved then
    setups = newSetups
    return true
  end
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
  local newSetups = shallowcopy(setups)
  if index then newSetups[index] = setup else table.insert(newSetups, setup) end
  return store(newSetups)
end

-- Returns false if the file can't be written.
local function remove(name)
  local index = find(name)
  if not index then return true end
  local newSetups = shallowcopy(setups)
  table.remove(newSetups, index)
  return store(newSetups)
end

M.getAll = getAll
M.exists = function(name) return find(name) ~= nil end
M.save = save
M.remove = remove

return M
