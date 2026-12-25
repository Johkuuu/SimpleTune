-- SimpleTune: lists the parts of a build that came from a code, for the player. A code only
-- has the parts' names from the game's files. Their readable names are known if the player
-- is in the same car model; reading another car's files just for this would take too long.

local M = {}

local jbeamIO = require("jbeam/io")
local carParts = require("simpleTune/parts/carParts")
local names = require("simpleTune/names")

local function getKnownParts(build)
  if not simpleTune_builds.isForCurrentModel(build) then return {} end
  local ok, parts = pcall(function()
    return jbeamIO.getAvailableParts(carParts.getIoCtx(simpleTune_bridge.getState().vehicleId))
  end)
  return ok and parts or {}
end

local function addParts(lines, parts, known)
  local paths = tableKeys(parts or {})
  table.sort(paths)
  for _, path in ipairs(paths) do
    local partName = parts[path]
    local info = known[partName]
    local name = info and names.translate(info.description)
    if partName ~= "" then table.insert(lines, name and name ~= "" and name or partName) end
  end
end

-- Returns a list of text lines, like the details of a saved build (see builds.lua).
function M.make(build)
  local lines, known = {}, getKnownParts(build)
  if build.gearbox then table.insert(lines, "Gearbox: " .. tostring(build.gearbox.name or build.gearbox.part)) end
  for _, kit in pairs(build.kits or {}) do table.insert(lines, "Kit: " .. tostring(kit.name or kit.part)) end
  addParts(lines, build.engine and build.engine.parts, known)
  addParts(lines, build.carParts, known)
  return lines
end

return M
