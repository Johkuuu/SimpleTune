-- SimpleTune: tells the player what a saved build asks for that is not there any more,
-- for example because the mod it came from was removed.

local M = {}

-- what: how the text starts. part: an engine or a kit of a build, see builds.lua.
function M.describe(what, part)
  if part.mod then return what .. " comes from the mod \"" .. part.mod .. "\", which is not installed or not active." end
  return what .. " was not found. It may come from another game version or from a mod that is not active."
end

-- A build is loaded without a kit or car part that is gone. Returns a text about it, or nil.
function M.findExtras(build, skippedParts)
  for kind, kit in pairs(build.kits or {}) do
    if not simpleTune_catalog.hasPart(kit.folder, kit.part) then
      return "The build was loaded without its kit. " .. M.describe("The " .. kind, kit)
    end
  end
  if skippedParts > 0 then
    return string.format("The build was loaded, but %d of its parts were not found and were left as they are. "
      .. "They may come from a mod that is not active.", skippedParts)
  end
  return nil
end

return M
