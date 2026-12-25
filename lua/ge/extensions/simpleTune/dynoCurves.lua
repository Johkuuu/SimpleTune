-- SimpleTune: the torque curves the car sends, for the Dyno page.
-- Responsibility: check a curve the car has sent, lead it down to 0 RPM, read it between its
-- points, and tell whether two curves are the same.
--
-- A curve as used here: {rpm, torque, power (lists; Nm and bhp), count, peakPower,
-- peakPowerRPM, peakTorque, peakTorqueRPM, firstRPM (where the car's own numbers begin)}.

local M = {}

local hpPerNmRPM = math.pi / 30 / 745.7 -- mechanical horsepower (bhp), as the rest of the mod uses
local mostPoints, highestRPM, highestTorque = 400, 100000, 1000000 -- more than this is no engine
local sameShare = 0.005 -- of the peak torque; two measurements of one engine differ by less
local startSteps = 16 -- of the arc below firstRPM
local slopeLength = 25 -- RPM; the arc ends as steep as the curve goes on over this distance

local checked = setmetatable({}, {__mode = "k"}) -- curve as the car sent it -> curve, or false if it is no use

local function isBetween(value, lowest, highest)
  return type(value) == "number" and value >= lowest and value <= highest
end

-- The car sends the curve of a combustion engine from its idle speed up, as it does not run any slower.
-- (Further down the game's own numbers are zero, with a sudden step.) An arc leads the lines of
-- the chart from there down to zero, without a bend. It is only there for the looks.
local function addStart(curve)
  local first, torque = curve.rpm[1], curve.torque[1]
  curve.firstRPM = first
  if first <= 0 then return end
  local slope = ((M.readAt(curve, "torque", first + slopeLength) or torque) - torque) / slopeLength * first
  slope = math.max(0, math.min(slope, torque * 2)) -- so that the arc never goes down again
  for i = startSteps - 1, 0, -1 do
    local share = i / startSteps
    local value = share * (2 * torque - slope + (slope - torque) * share)
    table.insert(curve.rpm, 1, first * share)
    table.insert(curve.torque, 1, value)
    table.insert(curve.power, 1, value * first * share * hpPerNmRPM)
  end
  curve.count = curve.count + startSteps
end

-- The car's numbers come as text and any of them can be missing, so a point without both of
-- its numbers is left out.
local function check(sent)
  local curve = {rpm = {}, torque = {}, power = {}, count = 0, peakPower = 0, peakTorque = 0}
  if type(sent.rpm) ~= "table" or type(sent.torque) ~= "table" then return false end
  local last = -1
  for i = 1, mostPoints do
    local rpm, torque = sent.rpm[i], sent.torque[i]
    if isBetween(rpm, last + 0.001, highestRPM) and isBetween(torque, 0, highestTorque) then
      local n, power = curve.count + 1, torque * rpm * hpPerNmRPM
      curve.rpm[n], curve.torque[n], curve.power[n], curve.count, last = rpm, torque, power, n, rpm
      if power > curve.peakPower then curve.peakPower, curve.peakPowerRPM = power, rpm end
      if torque > curve.peakTorque then curve.peakTorque, curve.peakTorqueRPM = torque, rpm end
    end
  end
  if curve.count < 2 or curve.peakPower <= 0 then return false end
  addStart(curve)
  return curve
end

-- sent: a result or the stock info of the car (see bridge.lua). Returns nil without a usable curve.
function M.get(sent)
  local raw = type(sent) == "table" and sent.curve
  if type(raw) ~= "table" then return nil end
  if checked[raw] == nil then checked[raw] = check(raw) end
  return checked[raw] or nil
end

-- The value of a curve between its points. key: "power" or "torque". Nil beyond its ends.
function M.readAt(curve, key, rpm)
  if rpm < curve.rpm[1] then return nil end
  local values = curve[key]
  for i = 2, curve.count do
    local from, to = curve.rpm[i - 1], curve.rpm[i]
    if rpm <= to then return values[i - 1] + (values[i] - values[i - 1]) * (rpm - from) / (to - from) end
  end
end

-- True if every point of one curve lies on the other one, as far as the car's own numbers go.
local function isOn(curve, other, tolerance)
  local first = math.max(curve.firstRPM, other.firstRPM)
  for i = 1, curve.count do
    local torque = curve.rpm[i] >= first and M.readAt(other, "torque", curve.rpm[i])
    if torque and math.abs(torque - curve.torque[i]) > tolerance then return false end
  end
  return true
end

function M.isSame(curve, other)
  if curve == other then return true end
  if math.abs(curve.rpm[curve.count] - other.rpm[other.count]) > 1 then return false end -- another rev limit
  local tolerance = math.max(curve.peakTorque, other.peakTorque) * sameShare
  return isOn(curve, other, tolerance) and isOn(other, curve, tolerance)
end

return M
