-- SimpleTune: walks the game's vehicle files and builds the parts index.
-- Only official content is read, so other mods never end up in the index.

local M = {}

local partReader = require("simpleTune/index/partReader")

local logTag = "simpleTune"
local vehiclesFolder = "/vehicles/"
-- Parsing every file would be slow. Most files mention none of these words,
-- and a plain text search is enough to skip them.
local keywords = {"mainEngine", "turbocharger", "supercharger"}

local function mentionsEngine(text)
  for _, keyword in ipairs(keywords) do
    if text:find(keyword, 1, true) then return true end
  end
  return false
end

local function readParts(filename)
  if not isOfficialContentVPath(filename) then return nil end -- checked first, so mod files are never even read
  local text = readFile(filename)
  if not text or not mentionsEngine(text) then return nil end
  local ok, parts = pcall(jsonDecode, text, filename)
  if ok and type(parts) == "table" then return parts end
  log("W", logTag, "Skipping unreadable file " .. filename)
  return nil
end

local function readVehicleInfo(folder)
  local ok, info = pcall(jsonReadFile, vehiclesFolder .. folder .. "/info.json")
  if not ok or type(info) ~= "table" then return nil end
  return {brand = info.Brand, name = info.Name}
end

local function addParts(index, parts, folder, filename)
  for partName, part in pairs(parts) do
    local ok, kind, entry = pcall(partReader.read, partName, part, folder, filename)
    if not ok then
      log("W", logTag, "Skipping part " .. partName .. " in " .. filename .. ": " .. tostring(kind))
    elseif kind then
      table.insert(kind == "engine" and index.engines or index.parts, entry)
      -- False marks a folder without readable info, so that it is only tried once.
      if index.vehicles[folder] == nil then index.vehicles[folder] = readVehicleInfo(folder) or false end
    end
  end
end

-- Must run inside a core_jobsystem job, so the game keeps running meanwhile.
-- onProgress receives a number from 0 to 1.
function M.scan(job, onProgress)
  local index = {engines = {}, parts = {}, vehicles = {}}
  local files = FS:findFiles(vehiclesFolder, "*.jbeam", -1, false, false)
  for i, filename in ipairs(files) do
    local parts = readParts(filename)
    local folder = filename:match("^/?vehicles/([^/]+)/")
    if parts and folder then addParts(index, parts, folder, filename) end
    onProgress(i / #files)
    job.yield()
  end
  for folder, info in pairs(index.vehicles) do
    if not info then index.vehicles[folder] = nil end
  end
  return index
end

return M
