-- SimpleTune (vehicle side): what a straight pipe does to the engine's torque.
-- Responsibility: work out the change in Nm at every engine speed.
--
-- The game gives every exhaust a torque loss that grows with the revs ("torqueModExhaust"),
-- about 20 Nm at 5000 RPM for a stock one and 2 to 12 Nm for its race exhausts. Race
-- exhausts keep a quarter to a half of the stock loss. A bare pipe still rubs on the
-- gas, so it keeps a part of the loss of the exhaust that is fitted, and never less
-- than the game's most open exhausts lose (about 3 % of the engine's torque at full
-- revs). On top of a race exhaust it therefore adds next to nothing.
-- Back pressure grows with the square of the gas flow, so there is little to win at low revs
-- and most near the rev limit. Published dyno runs (links in docs/DEVELOPMENT.md) show 2 to 6 % at the
-- power peak without boost and 6 to 10 % with a turbo, whose boost multiplies it.
-- An engine without boost also loses a little pull in the middle of its revs, because the wide
-- open pipe helps to empty the cylinders at other revs than the one it was built with. How much is a guess.

local M = {}

local keptLoss = 0.4      -- share of the fitted exhaust's loss that a bare pipe still has
local pipeLoss = 0.03     -- of the peak torque, at full revs: what any pipe costs
local biggestGain, biggestBoostedGain = 0.04, 0.1 -- of the torque at that engine speed, without and with boost
local dip = 0.02          -- of the torque, lost in the middle of the dip, without boost
local dipMiddle, dipWidth = 0.45, 0.2 -- of the rev range, the width to each side
local fullRelief = 0.04   -- a gain of this share of the torque counts as a fully restrictive exhaust

local limitRPM = 1 -- the rev limit the engine came with: moving it changes nothing at the same revs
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

-- Torque the straight pipe gives back, in Nm. The game's losses grow evenly with the revs, back pressure
-- with their square.
local function getGain(rpm)
  local fitted, revs = getLoss(rpm), math.min(rpm / limitRPM, 1)
  local bare = math.max(fitted * keptLoss, pipeLoss * peakTorque * revs)
  return math.max(fitted - bare, 0) * revs
end

-- torque: what the engine gives at that speed with the fitted exhaust, 0 or more. Returns Nm.
function M.getChange(rpm, torque)
  local change = math.min(getGain(rpm), (hasBoost and biggestBoostedGain or biggestGain) * torque)
  local distance = math.abs(rpm / limitRPM - dipMiddle) / dipWidth
  if not hasBoost and distance < 1 then change = change - dip * torque * math.cos(distance * math.pi / 2) ^ 2 end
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
  points, limitRPM = {}, math.max(device.maxRPM, 1)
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
