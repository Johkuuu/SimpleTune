-- SimpleTune: runs when the mod is activated, and again when the game has looked through its mods.

local folder = "/lua/ge/extensions/simpleTune/"

local function getVersionOnDisk()
  local code = readFile("/lua/ge/extensions/simpleTune.lua")
  return code and code:match('local version = "([^"]+)"')
end

-- A zip that was overwritten while the game had it open can't be read until the game is restarted.
local function canReadFiles()
  for _, path in ipairs(FS:findFiles(folder, "*.lua", -1, false, false)) do
    if not readFile(path) then return false end
  end
  return true
end

-- When the mod is replaced while the game runs, the old version stays in memory, and
-- extensions.load keeps what is loaded. The pages are only read when the window is first opened,
-- so they would come from the new version and ask the old one for things it doesn't have.
local function unloadOldVersion()
  local loaded = rawget(_G, "simpleTune")
  local version = loaded and getVersionOnDisk()
  if not version or version == loaded.version or not canReadFiles() then return end
  log("I", "simpleTune", string.format("Replacing version %s with %s", tostring(loaded.version), version))
  -- Each by its name: after a Lua reload (Ctrl+L) they no longer go together with the first one.
  local names = {"simpleTune"}
  for name in pairs(_G) do
    if type(name) == "string" and name:find("^simpleTune_") then table.insert(names, name) end
  end
  for _, name in ipairs(names) do extensions.unload(name) end
  -- The game forgets the extensions, but not the other files they have read.
  for path in pairs(package.loaded) do
    if type(path) == "string" and path:find("^simpleTune/") then package.loaded[path] = nil end
  end
end

local ok, err = pcall(unloadOldVersion)
if not ok then log("W", "simpleTune", "Could not take out the old version, restart the game: " .. tostring(err)) end

-- The unload mode must be set before loading, otherwise the mod manager logs a warning.
-- "manual" keeps the extension loaded across map and game mode changes.
setExtensionUnloadMode("simpleTune", "manual")
extensions.load("simpleTune")
