-- SimpleTune: tells the player what a saved build asks for that is not there any more,
-- for example because the mod it came from was removed.

local M = {}

-- what: how the text starts. part: an engine, gearbox or kit of a build, see builds.lua.
function M.describe(what, part)
  if part.mod then return what .. " comes from the mod \"" .. part.mod .. "\", which is not installed or not active." end
  return what .. " was not found. It may come from another game version or from a mod that is not active."
end

-- Returns a text if the build's engine can't be fitted, or nil.
function M.findEngine(build)
  local engine = build.engine or build.ownEngine
  if not engine then return nil end
  local isValid = type(engine.folder) == "string" and type(engine.part) == "string"
  if isValid and simpleTune_catalog.findEngine(engine.folder, engine.part) then return nil end
  return M.describe("This build's engine", isValid and engine or {})
end

-- Returns a text if one of the build's kits can't be fitted, or nil.
function M.findKit(build)
  for kind, kit in pairs(build.kits or {}) do
    if not simpleTune_catalog.hasPart(kit.folder, kit.part) then return M.describe("The " .. kind, kit) end
  end
end

-- Returns a text if the build's swapped gearbox can't be fitted, or nil.
function M.findGearbox(build)
  local gearbox = build.gearbox
  if gearbox and not simpleTune_catalog.findGearbox(gearbox.folder, gearbox.part) then return M.describe("The gearbox", gearbox) end
end

-- A build is loaded without a gearbox, kit or car part that is gone. Returns a text about it, or nil.
-- skippedParts, unplacedParts: see partsList.lua.
function M.findExtras(build, skippedParts, unplacedParts)
  local missingGearbox, missingKit = M.findGearbox(build), M.findKit(build)
  if missingGearbox then return "The build was loaded without its gearbox. " .. missingGearbox end
  if missingKit then return "The build was loaded without its kit. " .. missingKit end
  if skippedParts > 0 then
    return string.format("The build was loaded, but %d of its parts were not found and were left as they are. "
      .. "They may come from a mod that is not active.", skippedParts)
  end
  if unplacedParts > 0 then
    return string.format("The build was loaded. Parts left out, as this version of the car has no place for them: %d.",
      unplacedParts)
  end
  return nil
end

return M
