-- SimpleTune: Live Data tab. Round gauges with what the engine or motors do right now.
-- Responsibility: lay out the gauges that fit the car (see liveGauges.lua) and pin or
-- unpin one to the screen when the player clicks it (see pinnedGauges.lua).

local M = {}

local liveGauge = require("simpleTune/ui/liveGauge")
local liveGauges = require("simpleTune/ui/liveGauges")
local texts = require("simpleTune/ui/infoTexts").liveData
local warnings = require("simpleTune/ui/warnings")
local widgets = require("simpleTune/ui/widgets")

M.id = "liveData"
M.title = "Live Data"
M.group = "live" -- the menu category, see tabGroups.lua
M.order = 35
M.needsLive = true -- reads state.live (see mainWindow.lua)

local pinTip, unpinTip = "Click to pin this gauge to the screen.", "Pinned to the screen. Click to take it off."

local function drawGauges(gauges, state, live)
  local pins = simpleTune_ui_pinnedGauges
  liveGauge.beginRow()
  for _, gauge in ipairs(gauges) do
    if liveGauges.isShown(gauge, state, live) then
      local isPinned = pins.isPinned(gauge.key)
      local clicked, isHovered = liveGauge.drawCell(gauge.key, isPinned, liveGauges.read(gauge, state, live))
      if isHovered then widgets.showTooltip(isPinned and unpinTip or pinTip) end
      if clicked then pins.toggle(gauge.key) end
    end
  end
end

-- True if any gauge of the list has a value to show.
local function hasAny(gauges, state, live)
  for _, gauge in ipairs(gauges) do
    if liveGauges.isShown(gauge, state, live) then return true end
  end
  return false
end

function M.draw(state)
  local info, live = state.info, state.live
  if not info or not info.hasEngine then
    widgets.mutedText("Enter a vehicle with an engine or electric motors to see its live data.")
    return
  end
  if not live then
    widgets.mutedText("Waiting for data from the vehicle...")
    return
  end

  local isElectric = info.deviceType == "electricMotor"
  warnings.drawBroken(state)
  widgets.section(isElectric and "MOTORS" or "ENGINE", isElectric and texts.motors or texts.engine)
  drawGauges(liveGauges.engine, state, live)
  if hasAny(liveGauges.heat, state, live) then
    widgets.section(isElectric and "BATTERY" or "TEMPERATURES AND FUEL", isElectric and texts.battery or texts.heat)
    drawGauges(liveGauges.heat, state, live)
  end
  widgets.section("ON SCREEN", texts.pinned)
  widgets.mutedText("Click a gauge to pin it to the screen. It stays there when this window is closed.")
end

return M
