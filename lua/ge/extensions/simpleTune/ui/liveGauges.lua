-- SimpleTune: the gauges of the Live Data page and what each one shows.
-- Responsibility: the list of gauges, which of them fit the car, and each one's texts,
-- ring and color. Used by the Live Data page and by the gauges pinned to the screen.
-- The values come from lua/vehicle/simpleTune/liveData.lua.

local M = {}

local function peaks(state)
  return state.result or state.info.stock or {}
end

-- One entry per gauge. key: the value in the car's data, also the gauge's id. kind:
-- the unit kind in units.lua; without one, unit, factor and step say how it is shown.
-- max: the full ring, in the mod's own unit. The ring turns to the warning color above
-- warnAbove, above warnShare of max, or below warnBelow.
M.engine = {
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
M.heat = {
  {key = "coolantTemp", title = "Coolant", kind = "temperature", max = 130, warnAbove = 120},
  {key = "oilTemp", title = "Oil", kind = "temperature", max = 160, warnAbove = 150},
  {key = "exhaustTemp", title = "Exhaust", kind = "temperature", max = 1000},
  {key = "fuel", title = "Fuel", electricTitle = "Battery", unit = "%", factor = 100, step = 1, max = 1, warnBelow = 0.1}
}

M.byKey = {} -- key -> gauge
for _, list in ipairs({M.engine, M.heat}) do
  for _, gauge in ipairs(list) do M.byKey[gauge.key] = gauge end
end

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

-- True if the car has a value for this gauge now.
function M.isShown(gauge, state, live)
  if not live or not state.info or not state.info.hasEngine then return false end
  if type(live[gauge.key]) ~= "number" then return false end
  return not gauge.needsBoost or state.info.hasTurbocharger == true or state.info.hasSupercharger == true
end

-- Only for a gauge that isShown. Returns its title, value text, unit text, how full
-- the ring is (0 to 1) and the color name of the ring.
function M.read(gauge, state, live)
  local value = live[gauge.key]
  local max = type(gauge.max) == "function" and gauge.max(state, live) or gauge.max
  max = type(max) == "number" and max or 0
  updateTexts(gauge, value)
  local isElectric = state.info.deviceType == "electricMotor"
  local title = isElectric and gauge.electricTitle or gauge.title
  local fraction = max > 0 and math.min(math.max(value / max, 0), 1) or 0
  return title, gauge.valueText, gauge.unitText, fraction, isWarning(gauge, value, max) and "warning" or "text"
end

return M
