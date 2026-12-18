-- SimpleTune (vehicle side): what a straight pipe does to the engine's torque.
-- Responsibility: work out the change in Nm at every engine speed.
--
-- The game gives every exhaust a torque loss that grows with the revs ("torqueModExhaust"),
-- about 20 Nm at 5000 RPM for a stock one and 2 to 12 Nm for its race exhausts. Race
-- exhausts keep a quarter to a half of the stock loss. A bare pipe still rubs on the
-- gas, so it keeps a part of the loss of the exhaust that is fitted, and never less
-- than the game's most open exhausts lose (about 3 % of the engine's torque at full
-- revs). On top of a race exhaust it therefore adds next to nothing. On real cars that
-- is worth about 2 to 5 % at high revs, more with a turbo, whose boost multiplies it.
-- An engine without boost also loses a little pull at low revs, because the slow gas
-- in a wide open pipe no longer helps to empty the cylinders.

local M = {}

local keptLoss = 0.4      -- share of the fitted exhaust's loss that a bare pipe still has
local pipeLoss = 0.03     -- of the peak torque, at full revs: what any pipe costs
local biggestGain = 0.1   -- of the torque at that engine speed
local lowEndLoss = 0.02   -- of the torque, at a standstill, without boost
local lowEndShare = 0.4   -- of the rev range; above it nothing is lost
local fullRelief = 0.04   -- a gain of this share of the torque counts as a fully restrictive exhaust

local engine
local points = {} -- list of {rpm, loss in Nm}, sorted by rpm
local hasBoost = false
local peakTorque = 0
local relief = 0  -- 0 to 1: how much back pressure the straight pipe takes away

local function readLoss(device)
  local data = v.data[device.name] or {}
  if type(data.torqueModExhaust) ~= "table" then return end
  for _, row in pairs(tableFromHeaderTable(data.torqueModExhaust)) do
    local rpm, torque = tonumber(row.rpm), tonumber(row.torque)
    if rpm and torque then table.insert(points, {rpm, math.max(-torque, 0)}) end
  end
  table.sort(points, function(a, b) return a[1] < b[1] end)
end

-- Torque the fitted exhaust costs, in Nm. Like the game, the last value holds beyond the table.
local function getLoss(rpm)
  local count = #points
  if count == 0 then return 0 end
  if rpm <= points[1][1] then return points[1][2] end
  for i = 2, count do
    local low, high = points[i - 1], points[i]
    if rpm <= high[1] then return low[2] + (high[2] - low[2]) * (rpm - low[1]) / math.max(high[1] - low[1], 1) end
  end
  return points[count][2]
end

-- Torque the straight pipe gives back, in Nm.
local function getGain(rpm)
  local fitted = getLoss(rpm)
  local bare = math.max(fitted * keptLoss, pipeLoss * peakTorque * rpm / math.max(engine.maxRPM, 1))
  return math.max(fitted - bare, 0)
end

-- torque: what the engine makes at that speed with the fitted exhaust. Returns Nm.
function M.getChange(rpm, torque)
  torque = math.max(torque, 0)
  local change = math.min(getGain(rpm), biggestGain * torque)
  local edge = lowEndShare * engine.maxRPM
  if not hasBoost and rpm < edge then change = change - lowEndLoss * torque * (1 - rpm / edge) end
  return change
end

local function measureRelief(curve)
  local most = 0
  for _, point in ipairs(points) do
    local torque = curve[math.floor(point[1])] or 0
    if torque > 0 then most = math.max(most, getGain(point[1]) / (fullRelief * torque)) end
  end
  return math.min(most, 1)
end

-- Must run before the torque curve is changed.
function M.init(device)
  engine, points = device, {}
  hasBoost = device.turbocharger.isExisting == true or device.supercharger.isExisting == true
  peakTorque = 0
  for rpm, torque in pairs(device.torqueCurve) do
    if type(rpm) == "number" then peakTorque = math.max(peakTorque, torque) end
  end
  readLoss(device)
  relief = measureRelief(device.torqueCurve)
end

function M.getRelief() return relief end

return M
