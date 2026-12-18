-- SimpleTune: the straight pipe, a choice in the exhaust row that is no part of the game.
-- Responsibility: add it to the list of engine slots and act when the player picks it.
-- It changes the sound, torque and turbo (see exhaustSound.lua, exhaustFlow.lua and
-- exhaustTurbo.lua in lua/vehicle/simpleTune/) and is
-- stored with the tuning settings, so the car is not rebuilt.

local M = {}

local slotReader = require("simpleTune/parts/slotReader")

local straightPart = "simpleTune:straightPipe"
local straightOption = {part = straightPart, name = "Straight Pipe"}
local exhaustOrder = 6 -- where exhausts stand among the engine slots, see engineSlots.lua
local notThePipe = {"manifold", "header", "downpipe"}

local source -- the list of slots the shown list was made from
local shown  -- that list with the straight pipe added
local row    -- the row in it that offers the straight pipe

local function isPipe(slot)
  local label = slot.label:lower()
  for _, word in ipairs(notThePipe) do
    if label:find(word, 1, true) then return false end
  end
  return true
end

-- The row for the pipe itself, not the one for the manifolds.
local function findExhaust(slots)
  local first
  for _, slot in ipairs(slots) do
    if slot.category == "exhaust" then
      if isPipe(slot) then return slot end
      first = first or slot
    end
  end
  return first
end

local function newRow(slot)
  if not slot then -- this engine has only one exhaust in the game
    return {
      path = "simpleTune:exhaust", label = "Exhaust", category = "exhaust", order = exhaustOrder, kinds = {exhaust = true},
      source = "car", chosen = "", chosenName = "Stock exhaust", options = {{part = "", name = "Stock exhaust"}, straightOption}
    }
  end
  local copy = shallowcopy(slot)
  copy.fitted, copy.options = slot, shallowcopy(slot.options)
  table.insert(copy.options, straightOption)
  return copy
end

local function build(slots)
  local exhaust = findExhaust(slots)
  source, row, shown = slots, newRow(exhaust), {}
  for _, slot in ipairs(slots) do table.insert(shown, slot == exhaust and row or slot) end
  if not exhaust then
    table.insert(shown, row)
    slotReader.sort(shown)
  end
end

function M.isStraight()
  local settings = simpleTune_tuner.getSettings()
  return settings ~= nil and settings.exhaust == "straight"
end

local function canBeStraight()
  local info = simpleTune_bridge.getState().info
  return info ~= nil and info.stock ~= nil and info.stock.hasExhaustSound == true
end

-- slots: from simpleTune_parts.getSlots(). Returns the list to show; nothing is created
-- per frame.
function M.addTo(slots)
  if not canBeStraight() then return slots end
  if source ~= slots then build(slots) end
  local real = row.fitted
  if M.isStraight() then
    row.chosen, row.chosenName = straightPart, straightOption.name
  else
    row.chosen, row.chosenName = real and real.chosen or "", real and real.chosenName or "Stock exhaust"
  end
  return shown
end

-- The player picked an option in a row of the list from addTo.
function M.pick(slot, option)
  if slot ~= row then
    simpleTune_parts.fit(slot, option)
  elseif option == straightOption then
    simpleTune_tuner.change({exhaust = "straight"})
  else
    simpleTune_tuner.change({exhaust = "fitted"})
    local real = row.fitted
    if real and option.part ~= real.chosen then simpleTune_parts.fit(real, option) end
  end
end

function M.remove()
  if M.isStraight() then simpleTune_tuner.change({exhaust = "fitted"}) end
end

return M
