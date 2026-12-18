-- SimpleTune: Drivetrain tab. Gearing sliders that work while driving, and one
-- dropdown per drivetrain part.

local M = {}

local im = ui_imgui
local readiness = require("simpleTune/ui/readiness")
local slotTable = require("simpleTune/ui/slotTable")
local infoTexts = require("simpleTune/ui/infoTexts")
local partInfo = require("simpleTune/ui/partInfo").drivetrain
local gearboxOption = require("simpleTune/drivetrain/gearboxOption")
local widgets = require("simpleTune/ui/widgets")
local theme = require("simpleTune/ui/theme")

M.id = "drivetrain"
M.title = "Drivetrain"
M.group = "drivetrain" -- the menu category, see tabGroups.lua
M.order = 25

local sliderWidth = 420
local texts, common = infoTexts.drivetrain, infoTexts.common

local function describeDrivenWheels(driveline)
  if driveline.front and driveline.rear then return "All-wheel drive" end
  if driveline.front then return "Front-wheel drive" end
  if driveline.rear then return "Rear-wheel drive" end
  return "No wheels"
end

local function drawSummary(driveline)
  widgets.labelValue("Power goes to:", describeDrivenWheels(driveline))
  if driveline.hasGearbox then
    im.SameLine()
    widgets.labelValue("  Gears:", driveline.gearCount or "stepless")
  end
  widgets.info(texts.summary)
end

local function drawWarnings(driveline)
  if not driveline.front and not driveline.rear then
    widgets.errorText("The engine isn't connected to any wheels. Choose another transfer case or differential.")
  elseif driveline.hasLooseOutput then
    widgets.errorText("One side of a differential isn't connected, so the power gets lost. All-wheel drive needs both a front and a rear differential.")
  elseif driveline.isMismatched then
    widgets.errorText("The front and rear wheels are geared differently and will fight each other. Choose the same final drive for both.")
  end
end

local topSpeed = {} -- {speed, unit, rpm, text}, the last top speed shown

local function drawGearing(state, settings, ranges)
  local percent = widgets.slider("Gearing", (settings.gearing or 1) * 100, ranges.gearing.min * 100, ranges.gearing.max * 100, "%.0f %%", texts.gearing)
  if percent then simpleTune_tuner.change({gearing = math.floor(percent + 0.5) / 100}) end

  local maxRPM = state.result and state.result.maxRPM or state.info.maxRPM
  local speed, unit = simpleTune_units.speed(state.info.stock.driveline.speedPerRPM * (settings.gearing or 1) * maxRPM)
  speed = math.floor(speed + 0.5)
  if speed ~= topSpeed.speed or unit ~= topSpeed.unit or maxRPM ~= topSpeed.rpm then -- the text only when it changes
    topSpeed.speed, topSpeed.unit, topSpeed.rpm = speed, unit, maxRPM
    topSpeed.text = string.format("%.0f %s at %.0f RPM", speed, unit, maxRPM)
  end
  widgets.labelValue("Top gear reaches:", topSpeed.text)
  widgets.info(texts.topSpeed)
end

local function drawPowerSplit(settings, ranges)
  local percent = widgets.slider("Power to the rear", (settings.rearPower or ranges.rearPower.stock) * 100,
    ranges.rearPower.min * 100, ranges.rearPower.max * 100, "%.0f %%", texts.rearPower)
  if percent then simpleTune_tuner.change({rearPower = math.floor(percent + 0.5) / 100}) end
end

local function drawSliders(state)
  local settings, ranges = simpleTune_tuner.getSettings(), simpleTune_tuner.getRanges()
  if not settings or not ranges or not (ranges.gearing or ranges.rearPower) then return end
  widgets.section(ranges.gearing and "GEARING" or "POWER SPLIT")
  im.PushItemWidth(sliderWidth * theme.scale())
  if ranges.gearing then drawGearing(state, settings, ranges) end
  if ranges.rearPower then drawPowerSplit(settings, ranges) end
  im.PopItemWidth()
  if widgets.button("Stock##drivetrainSliders", settings.gearing ~= nil or settings.rearPower ~= nil) then
    simpleTune_tuner.resetDrivetrain()
  end
  widgets.info(common.stockSliders)
end

local hiddenFor, hiddenText -- the text is made once per list

local function getPartInfo(slot)
  if slot.category == "gearbox" and gearboxOption.isFitted() then return partInfo.swapGearbox end
  return partInfo[slot.category]
end

local function drawParts(slots)
  widgets.section("PARTS", common.parts)
  if #slots == 0 then
    widgets.mutedText("The game has no other drivetrain parts for this vehicle.")
    return
  end
  if widgets.button("Restore original drivetrain", simpleTune_drivetrain.hasChanges() or gearboxOption.isFitted()) then
    simpleTune_drivetrain.restoreOriginals(gearboxOption.clearEdit)
    return
  end
  widgets.info(common.restoreParts, "Restore original drivetrain")
  im.SameLine()
  widgets.mutedText("Choosing a part rebuilds the car on the spot.")
  local hidden = simpleTune_drivetrain.getHiddenLabels()
  if #hidden > 0 then
    if hidden ~= hiddenFor then hiddenFor, hiddenText = hidden, "Not listed, as it gets no drive with these parts: " .. table.concat(hidden, ", ") end
    widgets.mutedText(hiddenText)
  end
  local slot, option = slotTable.draw("simpleTuneDrivetrain", slots, getPartInfo)
  if slot then gearboxOption.pick(slot, option) end
  local note, isError = gearboxOption.getNote()
  if note then
    if isError then widgets.errorText(note) else widgets.mutedText(note) end
  end
end

function M.draw(state)
  local reason = readiness.getBlockReason(state.info, true)
  if reason then
    widgets.mutedText(reason)
    return
  end
  local driveline = state.info.stock and state.info.stock.driveline
  if driveline then
    drawSummary(driveline)
    drawWarnings(driveline)
    drawSliders(state)
  end
  local slots = gearboxOption.addTo(simpleTune_drivetrain.getShownSlots()) -- with the swap gearbox
  if slots then
    drawParts(slots)
  else
    widgets.errorText("The drivetrain parts could not be read. See the console for details.")
  end
end

return M
