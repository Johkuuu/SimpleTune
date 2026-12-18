-- SimpleTune: Live Data tab. Round gauges with what the engine or motors do right now.
-- Responsibility: pick the gauges that fit the car, scale them and make their texts.
-- The values come from lua/vehicle/simpleTune/liveData.lua while the window is open.

local M = {}

local im = ui_imgui
local liveGauge = require("simpleTune/ui/liveGauge")
local texts = require("simpleTune/ui/infoTexts").liveData
local warnings = require("simpleTune/ui/warnings")
local widgets = require("simpleTune/ui/widgets")

M.id = "liveData"
M.title = "Live Data"
M.group = "live" -- the menu category, see tabGroups.lua
M.order = 35

local function peaks(state)
  return state.result or state.info.stock or {}
end

-- One entry per gauge. key: the value in the car's data. kind: the unit kind in
-- units.lua; without one, unit, factor and step say how it is shown. max: the full
-- ring, in the mod's own unit. The ring turns to the warning color above warnAbove,
-- above warnShare of max, or below warnBelow. Values are in the mod's own units.
local engineGauges = {
  {key = "rpm", title = "Revs", unit = "RPM", factor = 1, step = 50, warnShare = 0.9,
    max = function(state) return peaks(state).maxRPM or state.info.maxRPM end},
  {key = "power", title = "Power", kind = "power", max = function(state) return peaks(state).power end},
  {key = "torque", title = "Torque", kind = "torque",
    max = function(state) local p = peaks(state) return p.highestTorque or p.torque end},
  {key = "boost", title = "Boost", kind = "pressure", needsBoost = true,
    max = function(_, live) return live.boostMax > 0 and live.boostMax or 20 end},
  {key = "throttle", title = "Throttle", unit = "%", factor = 100, step = 1, max = 1},
  {key = "load", title = "Engine load", unit = "%", factor = 100, step = 1, max = 1}
}

-- The game damages the engine above 120 degrees coolant and 150 degrees oil.
local heatGauges = {
  {key = "coolantTemp", title = "Coolant", kind = "temperature", max = 130, warnAbove = 120},
  {key = "oilTemp", title = "Oil", kind = "temperature", max = 160, warnAbove = 150},
  {key = "exhaustTemp", title = "Exhaust", kind = "temperature", max = 1000},
  {key = "fuel", title = "Fuel", electricTitle = "Battery", unit = "%", factor = 100, step = 1, max = 1, warnBelow = 0.1}
}

-- The shown value and unit of a gauge. Only made again when the rounded value or the
-- units change, as this runs every frame.
local function updateTexts(gauge, value)
  local units = simpleTune_units
  local factor, offset, step, decimals, label = gauge.factor, 0, gauge.step, 0, gauge.unit
  if gauge.kind then
    local unit = units.get(gauge.kind)
    factor, offset, step, decimals, label = unit.factor, unit.offset, unit.step, unit.decimals, unit.label
  end
  local rounded = math.floor((value * factor + offset) / step + 0.5)
  local revision = units.revision()
  if rounded == gauge.rounded and revision == gauge.revision then return end
  gauge.rounded, gauge.revision = rounded, revision
  gauge.valueText = string.format("%." .. decimals .. "f", rounded * step)
  gauge.unitText = label
end

local function isWarning(gauge, value, max)
  return (gauge.warnAbove and value > gauge.warnAbove)
    or (gauge.warnShare and max > 0 and value > max * gauge.warnShare)
    or (gauge.warnBelow and value < gauge.warnBelow) or false
end

local function drawGauges(gauges, state, live, isElectric)
  local hasBoost = state.info.hasTurbocharger or state.info.hasSupercharger
  liveGauge.beginRow()
  for _, gauge in ipairs(gauges) do
    local value = live[gauge.key]
    if type(value) == "number" and (hasBoost or not gauge.needsBoost) then
      local max = type(gauge.max) == "function" and gauge.max(state, live) or gauge.max
      max = type(max) == "number" and max or 0
      updateTexts(gauge, value)
      local title = isElectric and gauge.electricTitle or gauge.title
      liveGauge.draw(title, gauge.valueText, gauge.unitText, max > 0 and value / max or 0,
        isWarning(gauge, value, max) and "warning" or "text")
    end
  end
end

-- True if any gauge of the list has a value to show.
local function hasAny(gauges, live)
  for _, gauge in ipairs(gauges) do
    if type(live[gauge.key]) == "number" then return true end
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
  drawGauges(engineGauges, state, live, isElectric)
  if hasAny(heatGauges, live) then
    widgets.section(isElectric and "BATTERY" or "TEMPERATURES AND FUEL", isElectric and texts.battery or texts.heat)
    drawGauges(heatGauges, state, live, isElectric)
  end
end

return M
