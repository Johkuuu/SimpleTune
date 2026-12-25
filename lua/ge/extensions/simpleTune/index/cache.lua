-- SimpleTune: saves the parts index as JSON, so the files are only scanned once per
-- game version and mod version. Changed mods are up to the caller, see catalog.lua.

local M = {}

local indexCheck = require("simpleTune/index/indexCheck")

local logTag = "simpleTune"
local cacheFile = "/temp/simpleTune/partsIndex.json"
local formatVersion = 7 -- raise this whenever the layout or the meaning of an entry changes

-- A new mod version can sort parts differently, so it gets a fresh scan as well.
local function getKey()
  local modVersion = simpleTune and simpleTune.version
  return string.format("%d|%s|%s|%s", formatVersion, tostring(beamng_version), tostring(beamng_buildnumber), tostring(modVersion))
end

-- Returns nil if there is no cache, it is out of date or any part of it is not as it should
-- be. Nothing of such a cache is used: the caller then reads every file again.
function M.load()
  if not FS:fileExists(cacheFile) then return nil end
  local ok, data = pcall(jsonReadFile, cacheFile)
  if not ok or type(data) ~= "table" then
    log("W", logTag, "The parts cache is damaged and will be rebuilt")
    return nil
  end
  if data.key ~= getKey() then return nil end
  local isChecked, isValid, reason = pcall(indexCheck.check, data.index)
  if isChecked and isValid then return data.index end
  log("W", logTag, "The parts cache is not usable and will be rebuilt: " .. tostring(isChecked and reason or isValid))
  return nil
end

function M.save(index)
  local ok, saved = pcall(jsonWriteFile, cacheFile, {key = getKey(), index = index})
  if not ok or not saved then log("W", logTag, "Could not save the parts cache") end
end

return M
