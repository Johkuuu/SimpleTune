-- SimpleTune: the swap gearbox (ZF 8HP70), a choice in the gearbox row that is no
-- part of the game. Responsibility: add it to the drivetrain list and act when the
-- player picks it. The gearbox itself is fitted by swapper.lua when the car is built.

local M = {}

local vehicleConfig = require("simpleTune/vehicleConfig")
local zf8hp70 = require("simpleTune/swap/zf8hp70")

local swapPart = "simpleTune:" .. zf8hp70.id
local swapOption = {part = swapPart, name = zf8hp70.name .. " (swap)"}
local ownName = "Car's own gearbox"
local hiddenWhenFitted = {clutch = true, converter = true} -- the 8HP brings its own converter

local source  -- the list of slots the shown list was made from
local shown   -- that list with the swap gearbox added
local row     -- the row in it that offers the swap gearbox
local madeForSwap -- whether shown was made with the swap gearbox fitted

local function getSwap()
  local vehicleId = simpleTune_bridge.getState().vehicleId
  return vehicleId and simpleTune_swapper.getGearbox(vehicleId)
end

function M.isFitted() return getSwap() ~= nil end

-- Only a car with a combustion engine and a gearbox can take it.
local function canSwap()
  local info = simpleTune_bridge.getState().info
  return info ~= nil and info.deviceType == "combustionEngine" and type(info.devices) == "table"
    and info.devices.gearbox ~= nil
end

local function findGearbox(slots)
  for _, slot in ipairs(slots) do
    if slot.category == "gearbox" then return slot end
  end
end

local function newRow(slot)
  if not slot then -- the gearbox comes with the engine, so the game offers no other
    return {path = "simpleTune:gearbox", label = "Gearbox", category = "gearbox", order = 1, kinds = {gearbox = true},
      source = "car", chosen = "", chosenName = ownName, options = {{part = "", name = ownName}, swapOption}}
  end
  local copy = shallowcopy(slot)
  copy.fitted, copy.options = slot, shallowcopy(slot.options)
  table.insert(copy.options, swapOption)
  return copy
end

local function build(slots, isSwapped)
  local gearbox = findGearbox(slots)
  source, madeForSwap, row, shown = slots, isSwapped, newRow(gearbox), {}
  if not gearbox then table.insert(shown, row) end
  for _, slot in ipairs(slots) do
    if slot == gearbox then
      table.insert(shown, row)
    elseif not (isSwapped and hiddenWhenFitted[slot.category]) then
      table.insert(shown, slot)
    end
  end
end

-- slots: from simpleTune_drivetrain.getShownSlots(). Returns the list to show; nothing
-- is created per frame.
function M.addTo(slots)
  if not slots or not canSwap() then return slots end
  local isSwapped = M.isFitted()
  if source ~= slots or madeForSwap ~= isSwapped then build(slots, isSwapped) end
  local real = row.fitted
  if isSwapped then
    row.chosen, row.chosenName = swapPart, swapOption.name
  else
    row.chosen, row.chosenName = real and real.chosen or "", real and real.chosenName or ownName
  end
  return shown
end

-- For the config edits of partGroup.lua: takes the swap gearbox out.
function M.clearEdit(entry) entry.gearbox = nil end

local function setSwap(fitted)
  local vehicleId = simpleTune_bridge.getState().vehicleId
  if not vehicleId then return end
  log("I", "simpleTune", fitted and ("Fitting the swap gearbox " .. zf8hp70.id) or "Restoring the car's own gearbox")
  local ok, err = pcall(function()
    local entry = vehicleConfig.getEntry(vehicleId)
    entry.gearbox = fitted and {id = zf8hp70.id} or nil
    vehicleConfig.save(vehicleId, entry)
  end)
  if not ok then log("E", "simpleTune", "Could not change the gearbox: " .. tostring(err)) end
end

-- The player picked an option in a row of the list from addTo.
function M.pick(slot, option)
  if slot ~= row then
    simpleTune_drivetrain.fit(slot, option)
  elseif option == swapOption then
    setSwap(true)
  elseif row.fitted and option.part ~= row.fitted.chosen then
    simpleTune_drivetrain.fit(row.fitted, option, M.isFitted() and M.clearEdit or nil) -- one rebuild for both
  else
    setSwap(false)
  end
end

-- Text for under the parts list, nil if there is nothing to say.
local note = {} -- {torque, revision, text}, the last text made
function M.getNote()
  local swap = getSwap()
  if not swap then return nil end
  if not swap.applied then return "The swap gearbox could not be fitted to this car: " .. tostring(swap.problem), true end
  local state = simpleTune_bridge.getState()
  local torque = state.result and state.result.torque or state.info and state.info.stock and state.info.stock.torque
  if not torque or torque <= (swap.ratedTorque or math.huge) then return nil end
  torque = math.floor(torque)
  local revision = simpleTune_units.revision()
  if note.torque ~= torque or note.revision ~= revision then
    note.torque, note.revision = torque, revision
    note.text = string.format("ZF rates the %s for %s. This engine makes about %s, so a real one would need upgraded clutches.",
      swap.name, simpleTune_units.text("torque", swap.ratedTorque), simpleTune_units.text("torque", torque))
  end
  return note.text, false
end

return M
