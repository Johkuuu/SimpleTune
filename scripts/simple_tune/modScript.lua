-- SimpleTune: runs when the mod is activated.
-- The unload mode must be set before loading, otherwise the mod manager logs a warning.
-- "manual" keeps the extension loaded across map and game mode changes.
setExtensionUnloadMode("simpleTune", "manual")
extensions.load("simpleTune")
