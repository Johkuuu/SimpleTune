-- SimpleTune: walks all vehicle files, the game's and those of other mods, and builds
-- the parts index. Only files that are new or changed since the last scan are read.
--
-- Index: files:    filename -> {stamp, mod, engines, gearboxes, parts}. The lists are left
--                  out if the file has none, mod if the file is the game's own.
--        vehicles: folder -> {brand, name}
--        modsKey:  the mods it was made with, see modFiles.lua
--        looseKey: the loose files of the user folder it was made with, see modFiles.lua

local M = {}

local indexCheck = require("simpleTune/index/indexCheck")
local modFiles = require("simpleTune/index/modFiles")
local partNames = require("simpleTune/partNames")
local partReader = require("simpleTune/index/partReader")

local logTag = "simpleTune"
local vehiclesFolder = "/vehicles/"
-- Parsing every file would be slow. Most files mention none of these words,
-- and a plain text search is enough to skip them.
local keywords = {"mainEngine", "turbocharger", "supercharger", "manualGearbox", "sequentialGearbox", "automaticGearbox", "dctGearbox",
  "cvtGearbox"}
local listKeys = {engine = "engines", gearbox = "gearboxes", part = "parts"} -- by the kinds of partReader.lua

local function mentionsKeyword(text)
  for _, keyword in ipairs(keywords) do
    if text:find(keyword, 1, true) then return true end
  end
  return false
end

local function readParts(filename)
  local text = readFile(filename)
  if not text or not mentionsKeyword(text) then return nil end
  local ok, parts = pcall(jsonDecode, text, filename)
  if ok and type(parts) == "table" then return parts end
  log("W", logTag, "Skipping unreadable file " .. filename)
  return nil
end

-- A name that can't be shown is left out, and the part or vehicle goes by its file name.
local function nameOrNil(value)
  return indexCheck.isName(value) and value or nil
end

local function readVehicleInfo(folder)
  local ok, info = pcall(jsonReadFile, vehiclesFolder .. folder .. "/info.json")
  if not ok or type(info) ~= "table" then return nil end
  return {brand = nameOrNil(info.Brand), name = nameOrNil(info.Name)}
end

local function addPart(entry, partName, part, folder, filename)
  if not partNames.isPart(partName) then return end
  local ok, kind, details = pcall(partReader.read, partName, part, folder, filename)
  if not ok then
    log("W", logTag, "Skipping part " .. partName .. " in " .. filename .. ": " .. tostring(kind))
  elseif kind then
    local key = listKeys[kind]
    details.mod = entry.mod
    details.name = nameOrNil(details.name)
    -- The same check as for the cache: what is not listed here would spoil the saved index.
    local isValid, reason = indexCheck.checkEntry(details, kind)
    if not isValid then
      log("W", logTag, "Skipping part " .. partName .. " in " .. filename .. ": " .. tostring(reason))
      return
    end
    entry[key] = entry[key] or {}
    table.insert(entry[key], details)
  end
end

local function readFileEntry(filename, folder, stamp, mod)
  local entry = {stamp = stamp, mod = mod}
  for partName, part in pairs(readParts(filename) or {}) do addPart(entry, partName, part, folder, filename) end
  return entry
end

-- One broken file of some mod must not end the scan.
local function scanFile(index, filename, known, lookup)
  local folder = filename:match("^/?vehicles/([^/]+)/")
  if not partNames.isFolder(folder) then return end
  local stamp, mod = lookup(filename)
  local entry = known[filename]
  if type(entry) ~= "table" or entry.stamp ~= stamp then entry = readFileEntry(filename, folder, stamp, mod) end
  index.files[filename] = entry
  if (entry.engines or entry.gearboxes or entry.parts) and index.vehicles[folder] == nil then
    index.vehicles[folder] = readVehicleInfo(folder) or false -- false: only tried once
  end
end

-- Must run inside a core_jobsystem job, so the game keeps running meanwhile.
-- onProgress receives a number from 0 to 1. known: the files of an older index, or nil.
function M.scan(job, onProgress, known)
  local index = {files = {}, vehicles = {}, modsKey = modFiles.getKey(), looseKey = modFiles.getLooseKey(job)}
  local lookup = modFiles.newLookup()
  local files = FS:findFiles(vehiclesFolder, "*.jbeam", -1, false, false)
  for i, filename in ipairs(files) do
    local ok, err = pcall(scanFile, index, filename, known or {}, lookup)
    if not ok then log("W", logTag, "Skipping file " .. filename .. ": " .. tostring(err)) end
    onProgress(i / #files)
    job.yield()
  end
  for folder, info in pairs(index.vehicles) do
    if not info then index.vehicles[folder] = nil end
  end
  return index
end

return M
