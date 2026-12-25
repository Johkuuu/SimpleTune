-- SimpleTune: Weight & Aero tab. Sliders that work while driving, and one dropdown per
-- aero part or removable weight.

local M = {}

local im = ui_imgui
local settingSliders = require("simpleTune/ui/settingSliders")
local slotTable = require("simpleTune/ui/slotTable")
local infoTexts = require("simpleTune/ui/infoTexts")
local partInfo = require("simpleTune/ui/partInfo").body
local widgets = require("simpleTune/ui/widgets")

M.id = "body"
M.title = "Weight & Aero"
M.group = "handling" -- the menu category, see tabGroups.lua
M.order = 30

local texts, common = infoTexts.body, infoTexts.common

local shown = {} -- the summary's numbers and their texts, only made again when a number changes

local function drawSummary(info, settings)
  local weight = info.weight
  local body, wheels = weight and widgets.finite(weight.body), weight and widgets.finite(weight.wheels)
  if not body or not wheels then return end
  local stock = body + wheels
  local now = wheels + body * (settings.weight or 1)
  local front = weight.frontShare and (weight.frontShare + (settings.balance or 0)) * 100
  local revision = simpleTune_units.revision()
  if now ~= shown.now or stock ~= shown.stock or front ~= shown.front or revision ~= shown.revision then
    shown.now, shown.stock, shown.front, shown.revision = now, stock, front, revision
    shown.nowText, shown.stockText = simpleTune_units.text("weight", now), simpleTune_units.text("weight", stock)
    shown.frontText = front and string.format("%.0f %%", front)
  end
  widgets.labelStrong("Weight:", shown.nowText)
  im.SameLine()
  widgets.labelValue("  Stock:", shown.stockText)
  if front then
    im.SameLine()
    widgets.labelValue("  On the front wheels:", shown.frontText)
  end
  widgets.info(texts.summary)
end

-- The sliders, made once. See settingSliders.lua.
local weightDisplay = {unit = "weight"}
local sliders = {
  weight = {name = "weight", label = "Body weight", display = "%.0f %%", scale = 100, info = texts.weight},
  balance = {name = "balance", label = "Weight to the front", display = "%+.0f %%", scale = 100, info = texts.balance},
  downforceFront = {name = "downforceFront", label = "Front downforce", display = weightDisplay, info = texts.downforceFront},
  downforceRear = {name = "downforceRear", label = "Rear downforce", display = weightDisplay, info = texts.downforceRear},
  drag = {name = "drag", label = "Air resistance", display = "%.0f %%", scale = 100, info = texts.drag}
}

local function drawSliders(ranges)
  local tuner = simpleTune_bodyTuner
  widgets.section("WEIGHT AND AERO")
  settingSliders.drawRow(tuner, ranges, sliders.weight, sliders.balance)
  settingSliders.drawRow(tuner, ranges, sliders.downforceFront, sliders.downforceRear)
  settingSliders.drawRow(tuner, ranges, sliders.drag)
  if widgets.button("Stock##bodySliders", not tableIsEmpty(tuner.getSettings())) then tuner.reset() end
  widgets.info(common.stockSliders)
end

local function drawParts(slots)
  widgets.section("PARTS", common.parts)
  if #slots == 0 then
    widgets.mutedText("The game has no aero parts or removable weight for this vehicle.")
    return
  end
  if widgets.button("Restore original body parts", simpleTune_body.hasChanges()) then
    simpleTune_body.restoreOriginals()
    return
  end
  widgets.info(texts.restore)
  im.SameLine()
  widgets.mutedText("Choosing a part rebuilds the car on the spot.")
  local slot, option = slotTable.draw("simpleTuneBody", slots, function(slot) return partInfo[slot.category] end)
  if slot then simpleTune_body.fit(slot, option) end
end

function M.draw(state)
  local info = state.info
  if not info then -- works without an engine too, for example on a trailer
    widgets.mutedText("Waiting for the vehicle...")
    return
  end
  local ranges, settings = simpleTune_bodyTuner.getRanges(), simpleTune_bodyTuner.getSettings()
  if ranges and settings and not tableIsEmpty(ranges) then
    drawSummary(info.body, settings)
    drawSliders(ranges)
  end
  local slots = simpleTune_body.getSlots()
  if slots then
    drawParts(slots)
  else
    widgets.errorText("The body parts could not be read. See the console for details.")
  end
end

return M
