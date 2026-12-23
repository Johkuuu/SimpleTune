-- SimpleTune: the section of the Drivetrain tab with one slider per forward gear, in two
-- columns, and the speed each gear reaches.

local M = {}

local im = ui_imgui
local gearRatios = require("simpleTune/gearRatios")
local infoTexts = require("simpleTune/ui/infoTexts")
local widgets = require("simpleTune/ui/widgets")
local theme = require("simpleTune/ui/theme")

local columnGap = 28 -- between the two columns
local narrowestSlider = 90
local texts, common = infoTexts.drivetrain, infoTexts.common
local finite = widgets.finite

local labels = {} -- gear -> label of its slider, made once
local displays = {} -- gear -> {speed, unit, text}, the format of its slider with the speed in it
local warnings = {} -- gear -> text, made once

local function getRatio(settings, driveline, gear)
  return finite(settings[gearRatios.getName(gear)]) or finite(driveline.gears[gear])
end

-- The speed a gear reaches at the engine's highest revs, its unit and those revs. gear: nil for
-- a gearbox without fixed gears. Nil if the car did not send one of the numbers.
function M.getSpeed(state, settings, gear)
  local driveline = state.info.stock.driveline
  local maxRPM = finite(state.result and state.result.maxRPM) or finite(state.info.maxRPM)
  local speedPerRPM = finite(driveline.speedPerRPM) -- in the stock top gear
  if not maxRPM or not speedPerRPM then return nil end
  if gear then
    local ratio, topRatio = getRatio(settings, driveline, gear), finite(driveline.gears[#driveline.gears])
    if not ratio or not topRatio or ratio <= 0 then return nil end
    speedPerRPM = speedPerRPM * topRatio / ratio
  end
  local speed, unit = simpleTune_units.speed(speedPerRPM * (finite(settings.gearing) or 1) * maxRPM)
  return math.floor(speed + 0.5), unit, maxRPM
end

-- The slider shows everything behind the number as its unit.
local function getDisplay(state, settings, gear)
  local speed, unit = M.getSpeed(state, settings, gear)
  if not speed then return "%.2f" end
  local display = displays[gear]
  if not display then display = {} displays[gear] = display end
  if display.speed ~= speed or display.unit ~= unit then
    display.speed, display.unit = speed, unit
    display.text = string.format("%%.2f  to %.0f %s", speed, unit)
  end
  return display.text
end

local function drawSlider(state, settings, range, gear)
  local name = gearRatios.getName(gear)
  labels[gear] = labels[gear] or "Gear " .. gear
  local ratio = widgets.rangeSlider(labels[gear], settings[name], range, 1, getDisplay(state, settings, gear))
  if ratio then simpleTune_tuner.change({[name] = math.floor(ratio * 100 + 0.5) / 100}) end
end

-- A gear that is not longer than the one before it, if the player made it so. Some gearboxes
-- are built that way.
local function findWrongOrder(settings, driveline)
  for gear = 2, #driveline.gears do
    local isOwn = settings[gearRatios.getName(gear)] or settings[gearRatios.getName(gear - 1)]
    local ratio, before = getRatio(settings, driveline, gear), getRatio(settings, driveline, gear - 1)
    if isOwn and ratio and before and ratio >= before then return gear end
  end
end

function M.draw(state)
  local settings, ranges = simpleTune_tuner.getSettings(), simpleTune_tuner.getRanges()
  local driveline = state.info.stock.driveline
  if not settings or not ranges or not ranges[gearRatios.getName(1)] then return end -- no gears that can be changed

  widgets.section("GEAR RATIOS", texts.gears)
  local secondColumn = math.floor(im.GetContentRegionAvailWidth() / 2)
  local width = math.max(secondColumn - columnGap * theme.scale(), narrowestSlider * theme.scale())
  im.PushItemWidth(width)
  local top
  for gear = 1, #driveline.gears do
    if gear % 2 == 0 then
      im.SetCursorPosX(secondColumn)
      im.SetCursorPosY(top) -- level with the left one
    end
    top = im.GetCursorPosY()
    drawSlider(state, settings, ranges[gearRatios.getName(gear)], gear)
  end
  im.PopItemWidth()

  local wrong = findWrongOrder(settings, driveline)
  if wrong then
    warnings[wrong] = warnings[wrong] or string.format("Gear %d is not longer than gear %d, so shifting up gives no more speed.", wrong, wrong - 1)
    widgets.status("warning", nil, warnings[wrong])
  end
  if widgets.button("Stock##gearRatios", gearRatios.isAnySet(settings)) then simpleTune_tuner.resetGears() end
  widgets.info(common.stockSliders)
end

return M
