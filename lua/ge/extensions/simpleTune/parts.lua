-- SimpleTune: engine parts of the current vehicle.
-- Responsibility: list the slots, fit the chosen parts and undo it again.
--
-- A swapped engine brings its own slots ("donor"). Radiators and nitrous belong to
-- the car's body, so those always come from the car's own parts ("car").

local M = {}

M.dependencies = {"simpleTune_bridge", "simpleTune_catalog", "simpleTune_swapper"}

local carParts = require("simpleTune/parts/carParts")
local donorResolver = require("simpleTune/swap/donorResolver")
local engineSlots = require("simpleTune/parts/engineSlots")
local originals = require("simpleTune/parts/originals")
local slotGroups = require("simpleTune/parts/slotGroups")
local slotReader = require("simpleTune/parts/slotReader")
local vehicleConfig = require("simpleTune/vehicleConfig")

local logTag = "simpleTune"
local carCategories = {cooling = true, nitrous = true}

local view       -- {vehicleId, slots, hasChanges}, nil if the parts have to be read again
local pending    -- a part that is being fitted: {vehicleId, name, power}
local lastChange -- {vehicleId, name, before, after}, power in hp

local function isSwapped(vehicleId)
  local swap = simpleTune_swapper.getSwap(vehicleId)
  return swap ~= nil and swap.applied
end

local function addSlots(slots, source, ioCtx, tree, accepts)
  for _, slot in ipairs(slotReader.read(ioCtx, tree, engineSlots.newClassifier(ioCtx, accepts))) do
    slot.source = source
    table.insert(slots, slot)
  end
end

local function readSlots(vehicleId)
  local slots = {}
  local swapped = isSwapped(vehicleId)
  addSlots(slots, "car", carParts.getIoCtx(vehicleId), vehicleConfig.getPartsTree(vehicleId), function(category)
    return not swapped or carCategories[category] == true
  end)
  if swapped then
    local engine = vehicleConfig.getEntry(vehicleId).engine
    local tree, ioCtx = donorResolver.getPartsTree(engine.folder, engine.part, engine.parts)
    addSlots(slots, "donor", ioCtx, tree, function(category) return not carCategories[category] end)
  end
  slotReader.sort(slots)
  return slots
end

local function readView(vehicleId)
  local entry = vehicleConfig.getEntry(vehicleId)
  local changed = carParts.splitOriginals(vehicleId, entry, vehicleConfig.getPartsTree(vehicleId), slotGroups.engine)
  local hasDonorParts = entry.engine ~= nil and entry.engine.parts ~= nil
  local hasKits = entry.kits ~= nil -- see boostKits.lua
  return {vehicleId = vehicleId, slots = readSlots(vehicleId), hasChanges = changed ~= nil or hasDonorParts or hasKits}
end

local pendingSeconds = 30

local function getView()
  local vehicleId = simpleTune_bridge.getState().vehicleId
  if not vehicleId then return {} end
  if not view or view.vehicleId ~= vehicleId then
    local ok, result = pcall(readView, vehicleId)
    if not ok then ok, result = pcall(readView, vehicleId) end -- see partGroup.lua
    if not ok then log("E", logTag, "Could not read the engine parts: " .. tostring(result)) end
    view = ok and result or {vehicleId = vehicleId}
  end
  return view
end

local function startChange(vehicleId, name)
  local info = simpleTune_bridge.getState().info
  pending = {vehicleId = vehicleId, name = name, power = info and info.stock and info.stock.power, time = os.time()}
  view = nil
  log("I", logTag, "Changing parts: " .. name)
end

local function fitPart(vehicleId, slot, partName)
  local entry = vehicleConfig.getEntry(vehicleId)
  if slot.source == "donor" then
    entry.engine.parts = entry.engine.parts or {}
    entry.engine.parts[slot.path] = partName
    vehicleConfig.save(vehicleId, entry)
    return
  end
  local tree = vehicleConfig.getPartsTree(vehicleId)
  carParts.fit(vehicleId, entry, tree, slot.path, partName)
  vehicleConfig.save(vehicleId, entry, tree)
end

-- slot and option come from getSlots(). The vehicle is rebuilt in place.
local function fit(slot, option)
  local vehicleId = simpleTune_bridge.getState().vehicleId
  startChange(vehicleId, slot.label .. " - " .. option.name)
  local ok, err = pcall(fitPart, vehicleId, slot, option.part)
  if not ok then
    pending = nil
    log("E", logTag, "Could not fit the part: " .. tostring(err))
  end
end

-- Puts back the parts the car and the swapped engine came with, and takes off the turbo
-- and supercharger kits. The engine and the parts of the other tabs stay.
local function restoreOriginals()
  local vehicleId = simpleTune_bridge.getState().vehicleId
  startChange(vehicleId, "Original parts")
  local ok, err = pcall(function()
    local entry, tree = vehicleConfig.getEntry(vehicleId), vehicleConfig.getPartsTree(vehicleId)
    local own, others = carParts.splitOriginals(vehicleId, entry, tree, slotGroups.engine)
    originals.restoreAll(own, tree)
    entry.originalParts = others
    if entry.engine then entry.engine.parts = nil end
    entry.kits = nil
    vehicleConfig.save(vehicleId, entry, tree)
  end)
  if not ok then
    pending = nil
    log("E", logTag, "Could not restore the parts: " .. tostring(err))
  end
end

local function getLastChange()
  return lastChange and lastChange.vehicleId == simpleTune_bridge.getState().vehicleId and lastChange or nil
end

-- The vehicle has (re)spawned, possibly with other parts.
local function onSimpleTuneEngineReady(vehicleId, info)
  view, lastChange = nil, nil
  -- A change whose rebuild never reported back must not be credited to a later respawn.
  local isRecent = pending and os.time() - pending.time <= pendingSeconds
  if isRecent and pending.vehicleId == vehicleId and pending.power and info.stock then
    lastChange = {vehicleId = vehicleId, name = pending.name, before = pending.power, after = info.stock.power}
  end
  pending = nil
end

M.onSimpleTuneEngineReady = onSimpleTuneEngineReady
-- The index decides which slots hold engine parts, so they are read again.
M.onSimpleTuneCatalogChanged = function() view = nil end

M.isCarCategory = function(category) return carCategories[category] == true end
-- Needs a loaded catalog. Returns nil if the parts could not be read.
M.getSlots = function() return getView().slots end
M.fit = fit
-- For a change that is made elsewhere, so that its effect on the power is shown too.
M.noteChange = function(name) startChange(simpleTune_bridge.getState().vehicleId, name) end
M.hasChanges = function() return getView().hasChanges == true end
M.restoreOriginals = restoreOriginals
M.getLastChange = getLastChange

return M
