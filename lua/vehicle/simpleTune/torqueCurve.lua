-- SimpleTune (vehicle side): engine power and rev range.
-- Responsibility: build a new torque curve from the engine's own one.

local M = {}

local min, max, floor = math.min, math.max, math.floor
local rpmToAV = math.pi / 30
local psToWatt = 735.499
local limiterMargin = 1.05 -- keep pulling a little past the limiter, so the limiter stays in charge

local engine
local stock -- {curve, lastRPM, endRPM, limitRPM, idleTorque, torqueData}

local function findLastRPM(curve)
  local last = 0
  for rpm in pairs(curve) do
    if type(rpm) == "number" then last = max(last, rpm) end
  end
  return last
end

-- Torque the engine loses to its own friction when it is in good condition.
local function getFriction(rpm)
  return stock.friction + stock.dynamicFriction * rpm * rpmToAV
end

function M.init(device)
  engine = device
  local data = v.data[device.name] or {}
  local lastRPM = findLastRPM(device.torqueCurve)
  stock = {
    curve = device.torqueCurve,
    lastRPM = lastRPM,
    -- Past this point the game's curve drops off quickly to end the rev range.
    endRPM = floor(min(data.maxRPM or device.maxRPM, device.maxAvailableRPM or math.huge, lastRPM)),
    limitRPM = device.maxRPM,
    idleTorque = device.idleTorque,
    friction = device.initialFriction or device.friction or 0,
    dynamicFriction = data.dynamicFriction or device.dynamicFriction or 0,
    torqueData = device.torqueData
  }
end

-- The stock curve, stretched so the engine keeps its power up to newEnd.
local function getStretchedTorque(rpm, newEnd)
  if newEnd <= stock.endRPM or rpm <= stock.endRPM then return stock.curve[rpm] or 0 end

  local endTorque = stock.curve[stock.endRPM] or 0
  local netTorque = endTorque - getFriction(stock.endRPM)
  local heldRPM = min(rpm, newEnd)
  local held = netTorque * stock.endRPM / heldRPM + getFriction(heldRPM)
  if rpm <= newEnd or endTorque <= 0 then return held end
  return held * (stock.curve[stock.endRPM + rpm - newEnd] or 0) / endTorque
end

local function buildStretched(limitRPM)
  local newEnd = stock.endRPM
  if limitRPM > stock.limitRPM then newEnd = max(newEnd, floor(limitRPM * limiterMargin)) end

  local curve = {}
  for key, value in pairs(stock.curve) do
    if type(key) ~= "number" then curve[key] = value end
  end
  for rpm = 0, stock.lastRPM + newEnd - stock.endRPM do
    curve[rpm] = getStretchedTorque(rpm, newEnd)
  end
  return curve
end

-- How much boost multiplies the torque at a given RPM, about 1 without boost.
local function newBoostLookup()
  local turbo = engine.turbocharger.isExisting and engine.turbocharger.getTorqueCoefs() or {}
  local supercharger = engine.supercharger.isExisting and engine.supercharger.getTorqueCoefs() or {}
  local lastRPM = floor(engine.maxRPM) - 1 -- the game doesn't estimate any further
  return function(rpm)
    rpm = min(rpm, lastRPM)
    return max((turbo[rpm] or 1) * (supercharger[rpm] or 1), 0.1)
  end
end

-- Scales what reaches the gearbox. Friction stays the same, so it has to be
-- left out, and a weak setting can't stall the engine.
local function multiply(curve, multiplier)
  local getBoostFactor = newBoostLookup()
  for rpm, torque in pairs(curve) do
    if type(rpm) == "number" then
      local useful = torque - getFriction(rpm) / getBoostFactor(rpm)
      curve[rpm] = torque + (multiplier - 1) * max(useful, 0)
    end
  end
end

-- For a part that adds or takes torque, like the straight pipe.
local function add(curve, getChange)
  for rpm, torque in pairs(curve) do
    if type(rpm) == "number" then curve[rpm] = torque + getChange(rpm, torque) end
  end
end

-- Call this after the rev limit and boost are set: the peak figures depend on both.
-- getChange(rpm, torque) is optional and returns the Nm to add at that engine speed.
function M.apply(multiplier, limitRPM, getChange)
  local isStock = multiplier == 1 and limitRPM <= stock.limitRPM and not getChange
  engine.torqueCurve = isStock and stock.curve or buildStretched(limitRPM)
  if getChange then add(engine.torqueCurve, getChange) end
  if multiplier ~= 1 then multiply(engine.torqueCurve, multiplier) end
  engine.idleTorque = engine.idleRPM and engine.torqueCurve[floor(engine.idleRPM)] or stock.idleTorque

  engine.torqueData = engine:getTorqueData()
  engine.maxPower = engine.torqueData.maxPower
  engine.maxTorque = engine.torqueData.maxTorque
  engine.maxPowerThrottleMap = engine.torqueData.maxPower * psToWatt
end

-- Peak torque compared to the untouched engine.
function M.getTorqueRatio()
  return stock.torqueData.maxTorque > 0 and engine.maxTorque / stock.torqueData.maxTorque or 1
end

return M
