-- SimpleTune: the axes of the Dyno page's chart.
-- Responsibility: choose round numbers for the three axes, so that both curves fit, and
-- make their labels. Everything is kept until the curves or the units change.

local M = {}

M.rows = 5 -- both side axes have the same number of steps, so that they share the lines of the grid
local mostColumns = 9
local rpmRounding = 100 -- the axis ends at such a number, so that the rev limit itself is on it
local closestColumn = 0.6 -- of a step; a round number closer than this to the start of the axis is left out

local roundSteps = {1, 1.5, 2, 2.5, 3, 4, 5, 6, 8, 10}
local rpmSteps = {1, 2, 2.5, 5, 10}
local axes = {} -- see M.get

-- The smallest round number that is not below value.
local function roundUp(value, steps)
  local unit = 10 ^ math.floor(math.log10(value))
  for _, step in ipairs(steps) do
    if step * unit >= value * 0.9999 then return step * unit end
  end
  return 10 * unit
end

local function getHighest(now, before, key)
  return math.max(now[key], before and before[key] or 0)
end

local function makeSide(kind, highest)
  local unit = simpleTune_units.get(kind)
  local step = roundUp(highest * unit.factor * 1.04 / M.rows, roundSteps) -- a little room above the curve
  local side = {factor = unit.factor / (step * M.rows), labels = {}}
  for row = 0, M.rows do side.labels[row] = string.format("%.6g", row * step) end
  return side
end

-- The first column is where the axis starts, the others are at round numbers.
local function makeColumns(firstRPM, lastRPM)
  local length = lastRPM - firstRPM
  local steps = firstRPM > 0 and mostColumns - 1 or mostColumns -- a start that is no round number is a column more
  local step, columns = roundUp(length / steps, rpmSteps), {{share = 0, label = string.format("%.0f", firstRPM)}}
  for rpm = math.ceil(firstRPM / step + closestColumn) * step, lastRPM, step do
    table.insert(columns, {share = (rpm - firstRPM) / length, label = string.format("%.0f", rpm)})
  end
  return columns
end

-- before: the curve to compare with, or nil. Returns {power, torque, firstRPM, lastRPM, columns}.
-- The axis of the revs starts where the curve of now does: at idle, or at 0 RPM for electric motors.
-- power and torque: {labels (0 is the lowest), factor}, where factor turns bhp or Nm
-- into a share of the axis. columns: list of {share, label}.
function M.get(now, before)
  local revision = simpleTune_units.revision()
  if axes.now ~= now or axes.before ~= before or axes.revision ~= revision then
    local lastRPM = math.max(now.rpm[now.count], before and before.rpm[before.count] or 0)
    lastRPM = math.ceil(lastRPM / rpmRounding) * rpmRounding
    local firstRPM = now.rpm[1] < lastRPM and now.rpm[1] or 0
    axes = {now = now, before = before, revision = revision,
      firstRPM = firstRPM, lastRPM = lastRPM, columns = makeColumns(firstRPM, lastRPM),
      power = makeSide("power", getHighest(now, before, "peakPower")),
      torque = makeSide("torque", getHighest(now, before, "peakTorque"))}
  end
  return axes
end

return M
