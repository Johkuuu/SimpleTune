-- SimpleTune: drivetrain parts of the current vehicle: gearbox, transfer case,
-- differentials and similar. They always come from the car itself.
--
-- Parts that follow another part are kept in step with it. A differential that gets
-- no drive, for example the front one behind a rear-wheel-drive transfer case, is
-- taken out and not listed. When it gets drive again it is listed and fitted with
-- the part that matches the car's other differential.

local M = {}

M.dependencies = {"simpleTune_bridge"}

local carParts = require("simpleTune/parts/carParts")
local counterpart = require("simpleTune/drivetrain/counterpart")
local driveCheck = require("simpleTune/drivetrain/driveCheck")
local group = require("simpleTune/parts/partGroup").new("drivetrain")
local slotTree = require("simpleTune/parts/slotTree")

local logTag = "simpleTune"

local ioCtxError -- the last error reading the car's parts
local shown -- {slots = the list it was made from, devices, list, hiddenLabels}
-- Set when the player fits a part: {vehicleId, time, rounds, noDrive, known, done, fits}, the three before the last
-- slot path -> true. fits: what to change in the rebuilt car, see partGroup.lua; nil until it is known.
local pending

local pendingSeconds = 30 -- a rebuild that takes longer has failed
local maxRounds = 3 -- a differential first, then the final drive inside it
local matched = {differential = true, finalDrive = true} -- kept the same as on the other axle

-- ioCtx and the car's devices, nil if the car hasn't reported them (yet).
local function getDrive()
  local state = simpleTune_bridge.getState()
  local devices = state.info and state.info.devices
  if not state.vehicleId or type(devices) ~= "table" then return nil end
  local ok, ioCtx = pcall(carParts.getIoCtx, state.vehicleId)
  if not ok and ioCtxError ~= tostring(ioCtx) then
    ioCtxError = tostring(ioCtx) -- this runs every frame, so each cause is logged once
    log("W", logTag, "Could not read the car's parts: " .. ioCtxError)
  end
  return ok and ioCtx or nil, devices
end

local function hasDrive(ioCtx, devices, slot)
  local ok, result = pcall(driveCheck.hasDrive, ioCtx, devices, slot)
  return not ok or result -- when in doubt the slot stays
end

-- The slots the player can do something with, and the labels of those left out.
local function getShown()
  local slots = group.getSlots()
  if not slots then return nil end
  local ioCtx, devices = getDrive()
  if shown and shown.slots == slots and shown.devices == devices then return shown end
  shown = {slots = slots, devices = devices, list = {}, hiddenLabels = {}}
  for _, slot in ipairs(slots) do
    if not ioCtx or hasDrive(ioCtx, devices, slot) then
      table.insert(shown.list, slot)
    else
      table.insert(shown.hiddenLabels, slot.label)
    end
  end
  return shown
end

local function findOption(slot, partName)
  for _, option in ipairs(slot.options) do
    if option.part == partName then return option end
  end
end

-- The part of the same kind on an axle that had drive all along, as the model.
local function findModel(slots, before, slot)
  for _, other in ipairs(slots) do
    if other.category == slot.category and other.path ~= slot.path and other.chosen ~= ""
      and before.known[other.path] and not before.noDrive[other.path] then
      return other.chosen
    end
  end
end

-- The option that matches the other axle, nil if there is nothing (better) to fit.
local function findMatch(ioCtx, devices, slots, before, slot)
  local model = findModel(slots, before, slot)
  if not model then return nil end
  local function isUsable(option) return driveCheck.wouldBeDriven(ioCtx, devices, option.part) ~= false end
  local find = slot.category == "differential" and counterpart.find or counterpart.findSame
  local option = find(ioCtx, slot.options, model, isUsable)
  return option and option.part ~= slot.chosen and option or nil
end

-- What has to change now that the car is rebuilt with the part the player picked. A rebuilt car
-- can report twice before the next frame, so nothing is noted here.
local function findFollowUps(before)
  local slots = group.getSlots()
  local ioCtx, devices = getDrive()
  local fits = {}
  if not slots or not ioCtx then return fits end
  for _, slot in ipairs(slots) do
    local drive = driveCheck.hasDrive(ioCtx, devices, slot)
    local none = findOption(slot, "")
    local isBack = before.noDrive[slot.path] or not before.known[slot.path]
    if not drive and slot.chosen ~= "" and none then
      table.insert(fits, {slot = slot, option = none}) -- it does nothing anymore
    elseif drive and isBack and matched[slot.category] and not before.done[slot.path] then
      -- A differential comes back empty, its final drive with the default ratio.
      local option = (slot.chosen == "" or slot.category ~= "differential") and findMatch(ioCtx, devices, slots, before, slot)
      if option then table.insert(fits, {slot = slot, option = option, isMatch = true}) end
    end
  end
  return fits
end

-- Remembers which slots had no drive, to tell afterwards which ones got it back. slot: the one the
-- player fits a part to, which is not changed again after that.
local function rememberDrive(slot)
  local state = simpleTune_bridge.getState()
  local before = pending
  if before and before.vehicleId == state.vehicleId and os.time() - before.time <= pendingSeconds then
    -- The car has not come back from the last part yet, so its drive can't be read. What it was like
    -- before that one still counts, together with what was matched to it since (see onUpdate).
    before.time, before.rounds, before.fits = os.time(), 0, nil
    before.done[slot.path] = true
    return
  end
  local ioCtx, devices = getDrive()
  pending = nil
  if not ioCtx then return end
  pending = {vehicleId = state.vehicleId, time = os.time(), rounds = 0, noDrive = {}, known = {}, done = {[slot.path] = true}}
  for _, other in ipairs(group.getSlots() or {}) do
    pending.known[other.path] = true
    if not hasDrive(ioCtx, devices, other) then pending.noDrive[other.path] = true end
  end
end

-- A part without drive is taken out, and the slots inside it go with it. If a part comes back there,
-- they are new ones.
local function forgetInside(before, path)
  for other in pairs(before.known) do
    if other ~= path and slotTree.isInside(other, path) then before.known[other], before.done[other] = nil, nil end
  end
end

-- One of the car's own gearboxes takes the place of a swapped one, see swapper.lua.
local function dropSwappedGearbox(entry) entry.gearbox = nil end

function M.fit(slot, option)
  rememberDrive(slot)
  group.fit(slot, option, slot.category == "gearbox" and dropSwappedGearbox or nil)
end

function M.onSimpleTuneEngineReady(vehicleId)
  group.invalidate()
  shown = nil
  local before = pending
  pending = nil
  if not before or before.vehicleId ~= vehicleId then return end
  -- Otherwise the follow-ups would be fitted to some later respawn of this vehicle.
  if os.time() - before.time > pendingSeconds then return end
  local ok, fits = pcall(findFollowUps, before)
  if not ok then
    log("E", logTag, "Could not match the drivetrain parts: " .. tostring(fits))
  elseif #fits > 0 then
    before.fits, pending = fits, before
  end
end

-- One frame later: a rebuild in the middle of onSimpleTuneEngineReady would leave the
-- modules that come after this one with the report of a car that is gone.
function M.onUpdate()
  if not pending or not pending.fits then return end
  local before, fits = pending, pending.fits
  before.fits, before.rounds, before.time = nil, before.rounds + 1, os.time()
  if before.rounds >= maxRounds then pending = nil end -- a fitted part can bring new slots
  for _, fit in ipairs(fits) do
    before.done[fit.slot.path] = fit.isMatch
    if not fit.isMatch then
      before.noDrive[fit.slot.path] = true
      forgetInside(before, fit.slot.path)
    end
  end
  group.fitAll("Matching the drivetrain parts to the new one", fits)
end

-- The follow-ups belong to the car the part was fitted to. The game also raises this when it
-- has rebuilt the car the player is in.
function M.onVehicleSwitched(_, newVehicleId)
  if pending and newVehicleId ~= pending.vehicleId then pending = nil end
end

local function onVehicleGone(vehicleId)
  if pending and pending.vehicleId == vehicleId then pending = nil end
end

M.onVehicleReplaced = onVehicleGone
M.onVehicleDestroyed = onVehicleGone

-- Every drivetrain slot, for saved builds. Nil if they could not be read.
M.getSlots = group.getSlots

-- The slots for the menu, nil if they could not be read.
function M.getShownSlots()
  local view = getShown()
  return view and view.list
end

-- Labels of the slots that are left out of the menu because they get no drive.
function M.getHiddenLabels()
  local view = getShown()
  return view and view.hiddenLabels or {}
end

M.hasChanges = group.hasChanges
M.restoreOriginals = group.restoreOriginals

return M
