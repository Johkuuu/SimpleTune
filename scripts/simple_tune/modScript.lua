-- SimpleTune: runs when the mod is activated, and again when the game has updated any mod.

-- An update while the game runs leaves the old version in memory, and extensions.load keeps what
-- is loaded. The pages are only read when the window is first opened, so they would come from the
-- new version and ask the old one for things it doesn't have. So the old version goes first.
local function unloadOldVersion()
  local loaded = rawget(_G, "simpleTune")
  if not loaded then return end
  local code = readFile("/lua/ge/extensions/simpleTune.lua")
  local version = code and code:match('local version = "([^"]+)"')
  if not version or version == loaded.version then return end
  log("I", "simpleTune", string.format("Updated from %s to %s while the game runs", tostring(loaded.version), version))
  extensions.unload("simpleTune")
  -- The game forgets the extensions, but not the files they have read with require.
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
