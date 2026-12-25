-- SimpleTune: the player's saved setups.
-- Responsibility: keep the list of named setups in a JSON file.

-- File: {schemaVersion, setups = {...}}. Before version 0.18.2 it was the bare list.

local M = {}

local setupCheck = require("simpleTune/setupCheck")

local schemaVersion = 1 -- raise this when a setup's layout changes in a way older versions can't read
local logTag = "simpleTune"
local setupsFile = "/settings/simpleTune/setups.json"
local backupName = "/settings/simpleTune/setups_backup_%s.json" -- with the date and time

local setups -- sorted list of {name, engine, settings, build}, see tuner.lua and builds.lua.
             -- Setups from before version 0.8.0 have no build.
local needsBackup = false -- the file holds something the list doesn't, so it is copied aside before the next save

-- A name that is not taken yet, also for a second copy within the same second. Old copies are the
-- player's and are never cleaned up.
local function getBackupName()
  local date = os.date("%Y%m%d_%H%M%S")
  local name, number = string.format(backupName, date), 1
  while FS:fileExists(name) do
    number = number + 1
    name = string.format(backupName, date .. "_" .. number)
  end
  return name
end

-- Copies the setups file aside for the player. Returns the copy's name, nil if it failed.
local function keepCopy()
  local backupFile = getBackupName()
  local ok, copied = pcall(function() return FS:copyFile(setupsFile, backupFile) end)
  if ok and copied ~= false and FS:fileExists(backupFile) then return backupFile end
  log("W", logTag, "Could not keep a copy of the saved setups as " .. backupFile)
end

-- The saved entries in what was read from the file, nil if it has no list of them. An
-- empty list is a good file. A file without a list is a damaged one, not an empty one.
local function findList(data)
  if type(data) ~= "table" then return nil end
  if type(data.setups) == "table" then return data.setups end
  -- The bare list of old versions has nothing but the entries in it.
  if data.setups == nil and data.schemaVersion == nil then return data end
  return nil
end

local function load()
  setups, needsBackup = {}, false
  if not FS:fileExists(setupsFile) then return end
  local ok, data = pcall(jsonReadFile, setupsFile)
  local list = ok and findList(data) or nil
  if not list then
    -- The next save would overwrite the file, so it is copied aside first: see store.
    log("W", logTag, "Could not read the saved setups. The file is copied aside before anything is saved over it")
    needsBackup = true
    return
  end
  if (tonumber(data.schemaVersion) or 0) > schemaVersion then
    log("W", logTag, "The saved setups come from a newer SimpleTune. Some of their details may not be used")
    needsBackup = true -- saving writes the older layout
  end
  local read = 0
  for _, saved in ipairs(list) do
    read = read + 1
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
  local held = 0
  for _ in pairs(list) do held = held + 1 end
  if held ~= read then -- a list with gaps or names in it: the loop above stops at the first one
    log("W", logTag, "The list of saved setups is damaged, so a part of it can't be read")
    needsBackup = true
  end
end

-- Whether the file may be written over: always, unless it holds something the list doesn't
-- and no copy of it could be made. needsBackup then stays, so that the next save tries again.
local function protectFile()
  if not needsBackup then return true end
  if FS:fileExists(setupsFile) then
    local backupFile = keepCopy()
    if not backupFile then return false end
    log("I", logTag, "Kept a copy of the saved setups as " .. backupFile)
  end
  needsBackup = false
  return true
end

-- Takes over the new list only if it could be written, so that the game never
-- shows something the file doesn't have.
local function store(newSetups)
  if not protectFile() then
    log("E", logTag, "Could not save the setups: the file holds setups that can't be read, and no copy of it could be made")
    return false
  end
  table.sort(newSetups, function(a, b) return a.name:lower() < b.name:lower() end)
  -- The last argument makes the game write to "setups.json.tmp" and rename that over the file once it
  -- is whole (jsonWriteFile in its common/utils.lua), so that a crash can't leave half a file.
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

-- Two names that differ only in capital letters are the same one. A list edited by hand can
-- still hold both, and then the one spelled exactly like that counts.
local function find(name)
  local found
  for i, setup in ipairs(getAll()) do
    if setup.name == name then return i end
    if setup.name:lower() == name:lower() then found = found or i end
  end
  return found
end

-- build can be nil. Replaces a setup with the same name. Returns false if the file can't be written.
local function save(name, engineName, settings, build)
  local setup = {name = name, engine = engineName, settings = deepcopy(settings), build = build}
  local index = find(name)
  local newSetups = shallowcopy(setups)
  if index then newSetups[index] = setup else table.insert(newSetups, setup) end
  return store(newSetups)
end

-- setup: an entry of getAll(). Returns false if the file can't be written.
local function remove(setup)
  local index = arrayFindValueIndex(getAll(), setup)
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
