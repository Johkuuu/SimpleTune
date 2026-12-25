-- SimpleTune: the list of engines, gearboxes and performance parts the rest of the mod uses.
-- Responsibility: load the index from cache or start a scan, and report status.
-- When the player's mods or loose vehicle files change, the index is brought up to date the
-- next time a page needs it. Raises the hook onSimpleTuneCatalogChanged when its content is new.

local M = {}

M.dependencies = {"core_jobsystem"}

local boostGain = require("simpleTune/index/boostGain")
local cache = require("simpleTune/index/cache")
local modFiles = require("simpleTune/index/modFiles")
local names = require("simpleTune/names")
local scanner = require("simpleTune/index/scanner")
local userSettings = require("simpleTune/userSettings")

local logTag = "simpleTune"
local scanTimePerFrame = 0.008 -- seconds
local checkTimePerFrame = 0.004 -- for the check of the loose files, which nobody waits for
local sharedFolder = "common"
local trafficFolder = "simple_traffic" -- mods also start their part names with it
local modsSetting = "modContent" -- "off" hides what other mods bring

local status = "idle" -- idle, scanning, ready or failed
local progress = 0
local failedAt -- os.time() of a failed scan
local hasNewFiles = false -- a vehicle file has changed during the scan
local retrySeconds = 30
local index -- see scanner.lua
local engines, gearboxes, parts = {}, {}, {} -- everything in the index, sorted by vehicle
local engineIds, gearboxIds, partIds = {}, {}, {} -- "folder/part" -> entry
local hasModContent = false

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
    entry.from = entry.mod and entry.vehicleName .. " (mod)" or entry.vehicleName
    entry.isTraffic = entry.folder == trafficFolder or entry.part:find("^" .. trafficFolder) ~= nil
  end
  table.sort(entries, function(a, b)
    if a.vehicleName ~= b.vehicleName then return a.vehicleName < b.vehicleName end
    if a.displayName ~= b.displayName then return a.displayName < b.displayName end
    return a.id < b.id
  end)
end

-- Some vehicles hold the same engine or gearbox twice, for different chassis versions.
-- The first copy in the list is kept, so the list's order decides which one.
-- getFigures: returns a text that is the same for entries that work the same.
local function markDuplicates(entries, getFigures)
  local seen = {}
  for _, entry in ipairs(entries) do
    -- A traffic copy is hidden by default, so it must not stand for one that isn't.
    local key = string.format("%s|%s|%s|%s|%s", entry.from, entry.displayName, tostring(entry.mod), tostring(entry.isTraffic), getFigures(entry))
    entry.isDuplicate = seen[key] == true
    seen[key] = true
  end
end

-- The weight is left out, as it may differ a little between chassis versions.
local function getEngineFigures(engine)
  if not engine.powerKW then return engine.id end -- without figures there is no telling whether two are the same
  return string.format("%d|%s|%s|%s", engine.powerKW, tostring(engine.torque), tostring(engine.maxRPM), tostring(engine.fuel))
end

-- Without known ratios there is no telling whether two are the same. A stepless gearbox has none.
local function getGearboxFigures(gearbox)
  if not gearbox.ratios then return gearbox.id end
  return gearbox.gearboxType .. " " .. table.concat(gearbox.ratios, " ")
end

-- A mod can bring a part under a name that is already taken in the same folder. The game
-- can only use one of them, so it is listed once.
local function collect(key, filenames)
  local list, ids = {}, {}
  for _, filename in ipairs(filenames) do
    for _, entry in ipairs(index.files[filename][key] or {}) do
      if not ids[entry.id] then
        ids[entry.id] = entry
        table.insert(list, entry)
        if entry.mod then hasModContent = true end
      end
    end
  end
  return list, ids
end

local function useIndex(newIndex, source)
  index, hasModContent = newIndex, false
  local filenames = tableKeys(index.files)
  table.sort(filenames)
  engines, engineIds = collect("engines", filenames)
  gearboxes, gearboxIds = collect("gearboxes", filenames)
  parts, partIds = collect("parts", filenames)
  addDisplayNames(engines)
  addDisplayNames(gearboxes)
  addDisplayNames(parts)
  markDuplicates(engines, getEngineFigures)
  markDuplicates(gearboxes, getGearboxFigures)
  status = "ready"
  log("I", logTag, string.format("Parts index ready (%s): %d engines, %d gearboxes, %d performance parts",
    source, #engines, #gearboxes, #parts))
  extensions.hook("onSimpleTuneCatalogChanged")
end

local function getAllParts(newIndex)
  local list = {}
  for _, file in pairs(newIndex.files) do
    for _, part in ipairs(file.parts or {}) do table.insert(list, part) end
  end
  return list
end

-- Called by the game when a mod was added, removed, switched on or off.
local function onModManagerStateChanged()
  if status ~= "ready" then return end -- a running scan checks again when it is done
  local ok, key = pcall(modFiles.getKey)
  if ok and key ~= index.modsKey then status = "idle" end
end

-- Called by the game when files have changed while it runs, for example a mod that is being
-- worked on in mods/unpacked. The next scan only reads what is new or changed.
local function onFilesChanged(files)
  if status ~= "ready" and status ~= "scanning" then return end
  for _, file in pairs(files) do
    local name = type(file) == "table" and file.filename
    if type(name) == "string" and name:find("%.jbeam$") and name:find("vehicles/", 1, true) then
      if status == "ready" then status = "idle" else hasNewFiles = true end
      return
    end
  end
end

-- Nothing tells about loose vehicle files in the user folder that have changed since the cache
-- was made, and listing them takes too long to wait for (see modFiles.lua). So the cache is put
-- to use first, and this job then finds out in the background whether it is still right.
local function looseCheckJob(job)
  local checkedIndex = index
  local key = modFiles.getLooseKey(job)
  if index ~= checkedIndex or status ~= "ready" or key == index.looseKey then return end
  log("I", logTag, "Loose vehicle files have changed since the parts cache was made")
  status = "idle"
end

local function scanJob(job)
  local timer = hptimer()
  hasNewFiles = false
  local ok, err = pcall(function()
    local newIndex = scanner.scan(job, function(value) progress = value end, index and index.files)
    boostGain.addTo(getAllParts(newIndex), job) -- kept in the cache with the rest
    cache.save(newIndex)
    useIndex(newIndex, string.format("scanned in %.1f s", timer:stop() / 1000))
    onModManagerStateChanged() -- the mods may have changed during the scan
    if hasNewFiles then status = "idle" end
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
    if index then return end -- only the mods have changed
    local cachedIndex = cache.load()
    if not cachedIndex then return end
    if cachedIndex.modsKey == modFiles.getKey() then
      useIndex(cachedIndex, "from cache")
      core_jobsystem.create(looseCheckJob, checkTimePerFrame)
    else
      index = cachedIndex -- the scan then only reads what has changed
    end
  end)
  if not ok then
    -- Nothing of a cache that could not be used is kept, so the scan reads every file again.
    log("W", logTag, "Could not use the parts cache: " .. tostring(err))
    index, hasModContent = nil, false
    engines, gearboxes, parts, engineIds, gearboxIds, partIds = {}, {}, {}, {}, {}, {}
    status = "idle"
  end
  if status == "ready" then return end

  status, progress = "scanning", 0
  core_jobsystem.create(scanJob, scanTimePerFrame)
end

-- model: the car's own folder. Its engine can also come from the shared folder.
local function findEngine(model, partName)
  if type(model) ~= "string" or type(partName) ~= "string" then return nil end
  return engineIds[model .. "/" .. partName] or engineIds[sharedFolder .. "/" .. partName]
end

local function isShowingMods() return userSettings.get(modsSetting) ~= "off" end

local function setShowingMods(isShown)
  userSettings.set(modsSetting, not isShown and "off" or nil)
  extensions.hook("onSimpleTuneCatalogChanged")
end

local function getStatus()
  return status, progress
end

M.ensureLoaded = ensureLoaded
M.getStatus = getStatus
M.getEngines = function() return engines end
M.findEngine = findEngine
M.getGearboxes = function() return gearboxes end
M.findGearbox = function(folder, partName) return gearboxIds[tostring(folder) .. "/" .. tostring(partName)] end
-- id: of an engine or a gearbox.
M.has = function(id) return engineIds[id] ~= nil or gearboxIds[id] ~= nil end
M.hasModContent = function() return hasModContent end
M.isShowingMods = isShowingMods
M.setShowingMods = setShowingMods
-- kind: "turbocharger" or "supercharger". Every whole one, sorted by vehicle.
M.getBoostUnits = function(kind)
  local units = {}
  local showsMods = isShowingMods()
  for _, part in ipairs(parts) do
    if part.category == kind and part.isWholeUnit and (showsMods or not part.mod) then table.insert(units, part) end
  end
  return units
end
M.hasPart = function(folder, partName) return partIds[folder .. "/" .. partName] ~= nil end
M.getPartCategory = function(folder, partName)
  local part = partIds[folder .. "/" .. partName]
  return part and part.category
end

M.onModManagerStateChanged = onModManagerStateChanged
M.onFilesChanged = onFilesChanged

return M
