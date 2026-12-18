-- SimpleTune (vehicle side): rev limiter.
-- Responsibility: where the limiter cuts in and how far the revs drop before the
-- power comes back.

local M = {}

local min, max = math.min, math.max
local rpmToAV = math.pi / 30

-- A dual-clutch gearbox opens its clutch 5% above the limit, so a soft stock
-- limiter must not let the engine get that far.
local maxOvershoot = 0.04

local savedFields = {"maxRPM", "maxAV", "revLimiterRPM", "revLimiterAV", "applyRevLimiter", "revLimiterMaxAVOvershoot",
  "revLimiterMaxAV", "invRevLimiterRange", "instantAfterFireCoef", "sustainedAfterFireCoef"}

local engine
local stock
local stockDropRPM = 0
local dropAV = 0

-- Works like the game's own "rpmDrop" limiter (combustionEngine.lua), with our drop.
-- It replaces the engine's applyRevLimiter and returns the throttle to use.
local function cutWithDrop(device, engineAV, throttle)
  local limitAV = min(device.revLimiterAV, device.tempRevLimiterAV)
  if device.revLimiterActive or engineAV > limitAV then
    device.revLimiterActive = engineAV > limitAV - dropAV -- gearbox logic and sounds watch this
    device.revLimiterWasActiveTimer = 0
    return 0
  end
  return throttle
end

-- The engine's own drop: "rpmDrop" and "timeBased" limiters have one, "soft" ones and
-- engines without a limiter don't.
local function readStockDrop(device)
  if not device.hasRevLimiter then return 0 end
  local av = device.revLimiterType == "rpmDrop" and device.revLimiterAVDrop
    or device.revLimiterType == "timeBased" and device.revLimiterMaxAVDrop
  return max(tonumber(av) or 0, 0) / rpmToAV
end

function M.init(device)
  engine = device
  stock = {}
  for _, field in ipairs(savedFields) do stock[field] = device[field] end
  stockDropRPM = readStockDrop(device)
end

function M.getStockLimit()
  return stock.maxRPM
end

function M.getStockDrop()
  return stockDropRPM
end

local function moveLimit(limitRPM)
  engine.maxRPM, engine.revLimiterRPM = limitRPM, limitRPM
  engine.maxAV, engine.revLimiterAV = limitRPM * rpmToAV, limitRPM * rpmToAV
  if stock.revLimiterMaxAVOvershoot then -- only engines with a soft stock limiter have these
    engine.revLimiterMaxAVOvershoot = min(stock.revLimiterMaxAVOvershoot, engine.maxAV * maxOvershoot)
    engine.revLimiterMaxAV = engine.maxAV + engine.revLimiterMaxAVOvershoot
    engine.invRevLimiterRange = 1 / engine.revLimiterMaxAVOvershoot
  end
end

-- limitRPM: nil for the stock limit. dropRPM: nil for the engine's own limiter.
function M.apply(limitRPM, dropRPM)
  for _, field in ipairs(savedFields) do engine[field] = stock[field] end
  engine.revLimiterActive = false

  local isMoved = limitRPM ~= nil and limitRPM ~= stock.maxRPM
  -- Some engines have no limiter at all, but a chosen limit has to work anyway.
  local useDrop = dropRPM ~= nil or (isMoved and not engine.hasRevLimiter)
  if isMoved or useDrop then moveLimit(limitRPM or stock.maxRPM) end
  if useDrop then
    dropAV = max(dropRPM or stockDropRPM, 0) * rpmToAV
    engine.applyRevLimiter = cutWithDrop
  end
  if not engine.isTempRevLimiterActive then engine:resetTempRevLimiter() end
end

return M
