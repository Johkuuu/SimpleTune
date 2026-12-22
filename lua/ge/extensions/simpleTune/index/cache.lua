-- SimpleTune: saves the parts index as JSON, so the files are only scanned once per
-- game version and mod version. Changed mods are up to the caller, see catalog.lua.

local M = {}

local logTag = "simpleTune"
local cacheFile = "/temp/simpleTune/partsIndex.json"
local formatVersion = 3 -- raise this whenever the index layout changes

-- A new mod version can sort parts differently, so it gets a fresh scan as well.
local function getKey()
  local modVersion = simpleTune and simpleTune.version
  return string.format("%d|%s|%s|%s", formatVersion, tostring(beamng_version), tostring(beamng_buildnumber), tostring(modVersion))
end

-- Returns nil if there is no cache or it is out of date.
function M.load()
  if not FS:fileExists(cacheFile) then return nil end
  local ok, data = pcall(jsonReadFile, cacheFile)
  if not ok or type(data) ~= "table" then
    log("W", logTag, "The parts cache is damaged and will be rebuilt")
    return nil
  end
  if data.key ~= getKey() then return nil end
  local index = data.index
  local valid = type(index) == "table" and type(index.files) == "table" and type(index.vehicles) == "table"
  return valid and index or nil
end

function M.save(index)
  local ok, saved = pcall(jsonWriteFile, cacheFile, {key = getKey(), index = index})
  if not ok or not saved then log("W", logTag, "Could not save the parts cache") end
end

return M
