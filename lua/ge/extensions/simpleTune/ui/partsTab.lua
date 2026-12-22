-- SimpleTune: Parts & Boost tab. One dropdown per slot of the current engine.

local M = {}

local im = ui_imgui
local exhaustOption = require("simpleTune/parts/exhaustOption")
local readiness = require("simpleTune/ui/readiness")
local slotTable = require("simpleTune/ui/slotTable")
local warnings = require("simpleTune/ui/warnings")
local partInfo = require("simpleTune/ui/partInfo")
local widgets = require("simpleTune/ui/widgets")

M.id = "parts"
M.title = "Parts & Boost"
M.group = "engine" -- the menu category, see tabGroups.lua
M.order = 20
M.needsLive = true -- reads state.live (see mainWindow.lua)

local texts, slotInfo = partInfo.partsTab, partInfo.engine

local function getInfo(slot)
  if slot.kinds.supercharger and slot.kinds.turbocharger then return slotInfo.forcedInduction end
  return slotInfo[slot.category]
end

local function canHaveBoost(slots)
  for _, slot in ipairs(slots) do
    if slot.kinds.turbocharger or slot.kinds.supercharger then return true end
  end
  return false
end

local function drawOutput(info)
  local stock = info.stock
  if not stock then return end
  widgets.labelValue("Output with these parts:", widgets.formatPeaks(stock))
  local nitrousPower = widgets.finite(stock.nitrousPower) -- the car's numbers can be missing
  if nitrousPower and nitrousPower > 0.5 then
    im.SameLine()
    im.TextUnformatted(widgets.unitText("nitrous", "power", nitrousPower, false, "(+", " with nitrous)"))
  end
  widgets.info(texts.output)
end

local function drawLastChange()
  local change = simpleTune_parts.getLastChange()
  if not change then return end
  im.SameLine()
  -- Both come from the car. Without one of them the change is not known and shown as "-".
  local before, after = widgets.finite(change.before), widgets.finite(change.after)
  widgets.labelValue("  Last change:", widgets.unitText("lastChange", "power", before and after and after - before, true))
  if im.IsItemHovered() then widgets.showTooltip(change.name) end -- a part name can hold a "%"
  widgets.info(texts.lastChange)
end

local function findSlotLabel(slots, category)
  for _, slot in ipairs(slots) do
    if slot.category == category then return slot.label end
  end
end

local torqueAdvice = {} -- slot label -> advice text, made once

local function drawWarnings(state, slots)
  if not state.info.stock then return end
  warnings.drawBroken(state)
  local label = findSlotLabel(slots, "internals")
  if label and not torqueAdvice[label] then
    torqueAdvice[label] = " Choose a stronger " .. label .. ", or turn on Indestructible engine in Quick Tune."
  end
  warnings.drawTorque(state, label and torqueAdvice[label])
end

function M.draw(state)
  if not readiness.drawCatalogStatus() then return end
  local reason = readiness.getBlockReason(state.info)
  if reason then
    widgets.mutedText(reason)
    return
  end
  local slots = simpleTune_parts.getSlots()
  if not slots then
    widgets.errorText("The parts could not be read. See the console for details.")
    return
  end

  slots = exhaustOption.addTo(slots) -- with the straight pipe
  slots = simpleTune_boostKits.addTo(slots) -- with the turbo and supercharger kits
  drawOutput(state.info)
  if #slots == 0 then
    widgets.mutedText("The game has no other parts for this engine.")
    return
  end
  local hasChangedParts = simpleTune_parts.hasChanges()
  if widgets.button("Restore original parts", hasChangedParts or exhaustOption.isStraight()) then
    exhaustOption.remove()
    if hasChangedParts then simpleTune_parts.restoreOriginals() end
    return
  end
  widgets.info(texts.restore)
  drawLastChange()
  widgets.mutedText(canHaveBoost(slots) and "Choosing a part rebuilds the car on the spot."
    or "Choosing a part rebuilds the car on the spot. No turbo or supercharger is made for this engine, but the two kits fit any.")
  drawWarnings(state, slots)
  local slot, option = slotTable.draw("simpleTuneParts", slots, getInfo)
  if not slot then return end
  if simpleTune_boostKits.isKitRow(slot) then
    simpleTune_boostKits.pick(slot, option)
  else
    exhaustOption.pick(slot, option)
  end
end

return M
