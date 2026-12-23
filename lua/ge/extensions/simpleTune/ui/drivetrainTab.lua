-- SimpleTune: Drivetrain tab. Sliders for the gearing and each gear that work while driving, and one
-- dropdown per drivetrain part.

local M = {}

local im = ui_imgui
local readiness = require("simpleTune/ui/readiness")
local gearRatios = require("simpleTune/gearRatios")
local gearSliders = require("simpleTune/ui/gearSliders")
local slotTable = require("simpleTune/ui/slotTable")
local infoTexts = require("simpleTune/ui/infoTexts")
local partInfo = require("simpleTune/ui/partInfo").drivetrain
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

-- The text for the speed of a stepless gearbox at the highest revs, "-" when the car did not
-- send one of the numbers it is counted from.
local function getTopSpeedText(state, settings)
  local speed, unit, maxRPM = gearSliders.getSpeed(state, settings)
  if not speed then return widgets.unavailable end
  if speed ~= topSpeed.speed or unit ~= topSpeed.unit or maxRPM ~= topSpeed.rpm then -- the text only when it changes
    topSpeed.speed, topSpeed.unit, topSpeed.rpm = speed, unit, maxRPM
    topSpeed.text = string.format("%.0f %s at %.0f RPM", speed, unit, maxRPM)
  end
  return topSpeed.text
end

-- The sliders' limits come from the car too: see widgets.rangeSlider.
local function drawGearing(state, settings, ranges)
  local gearing = widgets.finite(settings.gearing) or 1
  local percent = widgets.rangeSlider("Gearing", gearing, ranges.gearing, 100, "%.0f %%", texts.gearing)
  if percent then simpleTune_tuner.change({gearing = math.floor(percent + 0.5) / 100}) end
  if gearSliders.isAvailable(ranges) then return end -- each gear shows its own speed
  widgets.labelValue("Reaches:", getTopSpeedText(state, settings))
  widgets.info(texts.topSpeed)
end

local function drawPowerSplit(settings, ranges)
  local percent = widgets.rangeSlider("Power to the rear", settings.rearPower, ranges.rearPower, 100, "%.0f %%", texts.rearPower)
  if percent then simpleTune_tuner.change({rearPower = math.floor(percent + 0.5) / 100}) end
end

local function drawSliders(state)
  local settings, ranges = simpleTune_tuner.getSettings(), simpleTune_tuner.getRanges()
  local hasGears = ranges ~= nil and gearSliders.isAvailable(ranges)
  if not settings or not ranges or not (ranges.gearing or ranges.rearPower or hasGears) then return end
  widgets.section((ranges.gearing or hasGears) and "GEARING" or "POWER SPLIT", hasGears and texts.gears or nil)
  im.PushItemWidth(sliderWidth * theme.scale())
  if ranges.gearing then drawGearing(state, settings, ranges) end
  if ranges.rearPower then drawPowerSplit(settings, ranges) end
  im.PopItemWidth()
  if hasGears then gearSliders.draw(state, settings, ranges) end
  if widgets.button("Stock##drivetrainSliders", settings.gearing ~= nil or settings.rearPower ~= nil or gearRatios.isAnySet(settings)) then
    simpleTune_tuner.resetDrivetrain()
  end
  widgets.info(common.stockSliders)
end

local gearboxFor, gearboxText -- the text is made once per gearbox swap

-- The part list only holds the car's own gearboxes, and a swapped one takes their place.
local function drawSwappedGearbox(swap)
  if not swap or not swap.applied then return end
  if swap ~= gearboxFor then
    gearboxFor, gearboxText = swap, "Fitted from the Gearbox Swap page: " .. tostring(swap.name)
      .. ". It takes the place of the car's own one below, until you choose another there."
  end
  widgets.mutedText(gearboxText)
end

local hiddenFor, hiddenText -- the text is made once per list

local function drawParts(slots, gearboxSwap)
  widgets.section("PARTS", common.parts)
  if #slots == 0 then
    widgets.mutedText("The game has no other drivetrain parts for this vehicle.")
    return
  end
  if widgets.button("Restore original drivetrain", simpleTune_drivetrain.hasChanges()) then
    simpleTune_drivetrain.restoreOriginals()
    return
  end
  widgets.info(common.restoreParts, "Restore original drivetrain")
  im.SameLine()
  widgets.mutedText("Choosing a part rebuilds the car on the spot.")
  drawSwappedGearbox(gearboxSwap)
  local hidden = simpleTune_drivetrain.getHiddenLabels()
  if #hidden > 0 then
    if hidden ~= hiddenFor then hiddenFor, hiddenText = hidden, "Not listed, as it gets no drive with these parts: " .. table.concat(hidden, ", ") end
    widgets.mutedText(hiddenText)
  end
  local slot, option = slotTable.draw("simpleTuneDrivetrain", slots, function(slot) return partInfo[slot.category] end)
  if slot then simpleTune_drivetrain.fit(slot, option) end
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
  local slots = simpleTune_drivetrain.getShownSlots()
  if slots then
    drawParts(slots, state.info.gearboxSwap)
  else
    widgets.errorText("The drivetrain parts could not be read. See the console for details.")
  end
end

return M
