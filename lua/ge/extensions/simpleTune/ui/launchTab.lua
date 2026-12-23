-- SimpleTune: Launch & Boost tab. Launch control, and how much of the turbo boost each gear gets.
-- Everything here works while driving.

local M = {}

local im = ui_imgui
local gearColumns = require("simpleTune/ui/gearColumns")
local launchSettings = require("simpleTune/launchSettings")
local infoTexts = require("simpleTune/ui/infoTexts")
local readiness = require("simpleTune/ui/readiness")
local widgets = require("simpleTune/ui/widgets")
local theme = require("simpleTune/ui/theme")

M.id = "launch"
M.title = "Launch & Boost"
M.group = "engine" -- the menu category, see tabGroups.lua
M.order = 31
M.needsLive = true -- reads state.live (see mainWindow.lua)

local sliderWidth = 420
local texts, common = infoTexts.launch, infoTexts.common
local finite = widgets.finite

local stateTexts = {ready = "Ready", holding = "Holding the revs"}
local shownRange = {} -- the range of the slider, reused: it ends at the rev limit that is set now
local labels = {} -- gear -> label of its slider, made once
local displays = {} -- gear -> {pressure, revision, text}, the format of its slider with the pressure in it

local function drawLaunch(state, settings, ranges)
  widgets.section("LAUNCH CONTROL")
  local isOn = widgets.checkbox("Launch control", settings.launch == true, texts.launch)
  if isOn ~= nil then simpleTune_tuner.change({launch = isOn}) end

  local range, limit = ranges.launchRPM, finite(settings.revLimit) or finite(state.info.stock.revLimit)
  shownRange.min, shownRange.max, shownRange.stock = range.min, math.max(math.min(range.max, limit or range.max), range.min), range.stock
  im.PushItemWidth(sliderWidth * theme.scale())
  local revs = widgets.rangeSlider("Launch revs", math.min(settings.launchRPM or range.stock, shownRange.max), shownRange, 1, "%.0f RPM", texts.launchRPM)
  im.PopItemWidth()
  if revs then simpleTune_tuner.change({launchRPM = math.floor(revs / 50 + 0.5) * 50}) end

  widgets.labelValue("Now:", settings.launch and (stateTexts[state.live and state.live.launch] or widgets.unavailable) or "Off")
  widgets.mutedText("Stand still, hold the brake or the handbrake and press the throttle. Let go of the brake to start.")
end

-- The slider shows everything behind the number as its unit.
local function getDisplay(gear, share, fullBoost)
  if not fullBoost then return "%.0f %%" end
  local display, revision = displays[gear], simpleTune_units.revision()
  if not display then display = {} displays[gear] = display end
  local pressure = share * fullBoost
  if display.pressure ~= pressure or display.revision ~= revision then
    display.pressure, display.revision = pressure, revision
    display.text = "%.0f %%  up to " .. simpleTune_units.text("pressure", pressure)
  end
  return display.text
end

local function drawBoostSlider(gear, settings, ranges, fullBoost)
  local name = launchSettings.getBoostName(gear)
  labels[gear] = labels[gear] or "Gear " .. gear .. "##boost"
  local share = finite(settings[name]) or 1
  local percent = widgets.rangeSlider(labels[gear], share, ranges[name], 100, getDisplay(gear, share, fullBoost))
  if percent then simpleTune_tuner.change({[name] = math.floor(percent + 0.5) / 100}) end
end

local function drawBoost(state, settings, ranges)
  widgets.section("TURBO BOOST PER GEAR", texts.boostPerGear)
  if not ranges[launchSettings.getBoostName(1)] then
    widgets.mutedText(ranges.turboPSI and "This gearbox has no gears to set the boost for."
      or "This engine has no turbo. Parts & Boost has one for every engine.")
    return
  end
  local fullBoost = finite(settings.turboPSI) or finite(ranges.turboPSI and ranges.turboPSI.stock)
  gearColumns.draw(#state.info.stock.driveline.gears, drawBoostSlider, settings, ranges, fullBoost)
end

function M.draw(state)
  local info = state.info
  if info and info.deviceType == "electricMotor" then
    widgets.mutedText("Launch control and boost need a combustion engine.")
    return
  end
  local reason = readiness.getBlockReason(info)
  local settings, ranges = simpleTune_tuner.getSettings(), simpleTune_tuner.getRanges()
  if reason or not settings or not ranges then
    widgets.mutedText(reason or "This engine can't be tuned.")
    return
  end
  if ranges.launchRPM then drawLaunch(state, settings, ranges) end
  drawBoost(state, settings, ranges)
  im.Spacing()
  if widgets.button("Stock##launch", launchSettings.isAnySet(settings)) then simpleTune_tuner.resetLaunch() end
  widgets.info(common.stockSliders)
end

return M
