-- SimpleTune: the list of engines and performance parts the rest of the mod uses.
-- Responsibility: load the index from cache or start a scan, and report status.

local M = {}

M.dependencies = {"core_jobsystem"}

local boostGain = require("simpleTune/index/boostGain")
local cache = require("simpleTune/index/cache")
local names = require("simpleTune/names")
local scanner = require("simpleTune/index/scanner")

local logTag = "simpleTune"
local scanTimePerFrame = 0.008 -- seconds
local sharedFolder = "common"
local trafficFolder = "simple_traffic"

local status = "idle" -- idle, scanning, ready or failed
local progress = 0
local failedAt -- os.time() of a failed scan
local retrySeconds = 30
local index
local partCategories = {} -- "folder/part" -> category

local function getVehicleName(folder)
  if folder == sharedFolder then return "Shared" end
  local info = index.vehicles[folder]
  local name = info and names.translate(info.name)
  if not name then return folder end
  local brand = names.translate(info.brand)
  return brand and brand .. " " .. name or name
end

-- Readable names are added after loading, because they depend on the game's language.
local function addDisplayNames(entries)
  for _, entry in ipairs(entries) do
    entry.displayName = names.translate(entry.name) or entry.part
    entry.vehicleName = getVehicleName(entry.folder)
    entry.isTraffic = entry.folder == trafficFolder
  end
  table.sort(entries, function(a, b)
    if a.vehicleName ~= b.vehicleName then return a.vehicleName < b.vehicleName end
    if a.displayName ~= b.displayName then return a.displayName < b.displayName end
    return a.id < b.id
  end)
end

-- Some vehicles hold the same engine twice, for different chassis versions.
-- The first copy in the list is kept, so the list's order decides which one.
local function markDuplicates(engines)
  local seen = {}
  for _, engine in ipairs(engines) do
    local key = string.format("%s|%s|%d", engine.vehicleName, engine.displayName, engine.powerKW or 0)
    engine.isDuplicate = seen[key] == true
    seen[key] = true
  end
end

local function useIndex(newIndex, source)
  index = newIndex
  addDisplayNames(index.engines)
  addDisplayNames(index.parts)
  markDuplicates(index.engines)
  for _, part in ipairs(index.parts) do partCategories[part.id] = part.category end
  status = "ready"
  log("I", logTag, string.format("Parts index ready (%s): %d engines, %d performance parts",
    source, #index.engines, #index.parts))
end

local function scanJob(job)
  local timer = hptimer()
  local ok, err = pcall(function()
    local newIndex = scanner.scan(job, function(value) progress = value end)
    boostGain.addTo(newIndex.parts, job) -- kept in the cache with the rest
    cache.save(newIndex)
    useIndex(newIndex, string.format("scanned in %.1f s", timer:stop() / 1000))
  end)
  if not ok then
    status, failedAt = "failed", os.time()
    log("E", logTag, "Parts scan failed: " .. tostring(err))
  end
end

-- Does nothing if the index is already there or being built.
local function ensureLoaded()
  -- A failed scan is tried again after a while, in case the cause has gone away.
  if status == "failed" and os.time() - (failedAt or 0) >= retrySeconds then status = "idle" end
  if status ~= "idle" then return end
  local ok, err = pcall(function()
    local cachedIndex = cache.load()
    if cachedIndex then useIndex(cachedIndex, "from cache") end
  end)
  if not ok then log("W", logTag, "Could not use the parts cache: " .. tostring(err)) end
  if status == "ready" then return end

  status, progress = "scanning", 0
  core_jobsystem.create(scanJob, scanTimePerFrame)
end

-- model: the car's own folder. Its engine can also come from the shared folder.
local function findEngine(model, partName)
  if type(model) ~= "string" or type(partName) ~= "string" then return nil end
  for _, id in ipairs({model .. "/" .. partName, sharedFolder .. "/" .. partName}) do
    for _, engine in ipairs(index and index.engines or {}) do
      if engine.id == id then return engine end
    end
  end
end

local function getStatus()
  return status, progress
end

M.ensureLoaded = ensureLoaded
M.getStatus = getStatus
M.getEngines = function() return index and index.engines or {} end
M.findEngine = findEngine
-- kind: "turbocharger" or "supercharger". Every whole one in the game, sorted by vehicle.
M.getBoostUnits = function(kind)
  local units = {}
  for _, part in ipairs(index and index.parts or {}) do
    if part.category == kind and part.isWholeUnit then table.insert(units, part) end
  end
  return units
end
M.getPartCategory = function(folder, partName) return partCategories[folder .. "/" .. partName] end

return M
