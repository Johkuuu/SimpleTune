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
-- Returns true if an old version was there and has been taken out.
local function unloadOldVersion()
  local loaded = rawget(_G, "simpleTune")
  local version = loaded and getVersionOnDisk()
  if not version or version == loaded.version or not canReadFiles() then return false end
  log("I", "simpleTune", string.format("Replacing version %s with %s", tostring(loaded.version), version))
  -- After a Lua reload (Ctrl+L) the game takes each of them for one that somebody has asked for, and
  -- would keep it. Without that mark they all go with the first one.
  for name, module in pairs(_G) do
    if type(name) == "string" and name:find("^simpleTune_") and type(module) == "table" then module.__manuallyLoaded__ = nil end
  end
  extensions.unload("simpleTune")
  -- The game forgets the extensions, but not the other files they have read.
  for path in pairs(package.loaded) do
    if type(path) == "string" and path:find("^simpleTune/") then package.loaded[path] = nil end
  end
  return true
end

local ok, isReplaced = pcall(unloadOldVersion)
if not ok then log("W", "simpleTune", "Could not take out the old version, restart the game: " .. tostring(isReplaced)) end

-- The unload mode must be set before loading, otherwise the mod manager logs a warning.
-- "manual" keeps the extension loaded across map and game mode changes.
setExtensionUnloadMode("simpleTune", "manual")
extensions.load("simpleTune")

-- A car keeps the code it was built with, and its values are no longer stock, so that code can't be
-- replaced in place. The new pages miss what the old one does not report.
-- A toast and not a message, because the player is still in the mod manager.
if ok and isReplaced and be:getObjectCount() > 0 then
  ui_toast("Reload your car (Ctrl+R) or restart the game to use everything that is new.", "SimpleTune was updated", "info",
    {closeButton = true, timeOut = 20000})
end
