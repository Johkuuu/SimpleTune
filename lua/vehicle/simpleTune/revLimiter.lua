-- SimpleTune (vehicle side): rev limiter.
-- Responsibility: where the limiter cuts in and how the cut feels and sounds.

local M = {}

local min, max = math.min, math.max
local rpmToAV = math.pi / 30

local softRange = 0.02     -- soft cut: power fades out over this share of the limit
local hardDrop = 0.03      -- hard cut: revs fall by this share before power returns
local popCutTime = 0.12    -- pop & bang: seconds without ignition per cut
local popMaxDrop = 0.08
local popInstantFire = 1.2 -- exhaust bangs; the game's race engines use about the same
local popSustainedFire = 1.5

-- A dual-clutch gearbox opens its clutch 5% above the limit, so a soft stock
-- limiter must not let the engine get that far.
local maxOvershoot = 0.04

local savedFields = {"maxRPM", "maxAV", "revLimiterRPM", "revLimiterAV", "applyRevLimiter", "revLimiterMaxAVOvershoot",
  "revLimiterMaxAV", "invRevLimiterRange", "instantAfterFireCoef", "sustainedAfterFireCoef"}

local engine
local stock
local popTimer = 0

local function getLimitAV(device)
  return min(device.revLimiterAV, device.tempRevLimiterAV)
end

-- Gearbox logic and sounds watch these two fields.
local function markActive(device)
  device.revLimiterActive = true
  device.revLimiterWasActiveTimer = 0
end

-- These replace the engine's applyRevLimiter and return the throttle to use.
local cutStyles = {
  soft = function(device, engineAV, throttle)
    local limitAV = getLimitAV(device)
    if engineAV <= limitAV then return throttle end
    return throttle * max(1 - (engineAV - limitAV) / (limitAV * softRange), 0)
  end,

  hard = function(device, engineAV, throttle)
    local limitAV = getLimitAV(device)
    if engineAV > limitAV or (device.revLimiterActive and engineAV > limitAV * (1 - hardDrop)) then
      markActive(device)
      return 0
    end
    device.revLimiterActive = false
    return throttle
  end,

  pop = function(device, engineAV, throttle, dt)
    local limitAV = getLimitAV(device)
    popTimer = max(popTimer - dt, 0)
    if engineAV > limitAV and popTimer <= 0 then
      popTimer = popCutTime
      device:cutIgnition(popCutTime)
    end
    if popTimer > 0 and engineAV > limitAV * (1 - popMaxDrop) then
      markActive(device)
      return 0
    end
    device.revLimiterActive = false
    return throttle
  end
}

function M.init(device)
  engine = device
  stock = {}
  for _, field in ipairs(savedFields) do stock[field] = device[field] end
end

function M.getStockLimit()
  return stock.maxRPM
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

-- limitRPM: nil for the stock limit. cutStyle: "stock", "soft", "hard" or "pop".
function M.apply(limitRPM, cutStyle)
  for _, field in ipairs(savedFields) do engine[field] = stock[field] end
  engine.revLimiterActive = false

  local isMoved = limitRPM ~= nil and limitRPM ~= stock.maxRPM
  local style = cutStyles[cutStyle]
  -- Some engines have no limiter at all, but a chosen limit has to work anyway.
  if not style and isMoved and not engine.hasRevLimiter then style = cutStyles.hard end
  if isMoved or style then moveLimit(limitRPM or stock.maxRPM) end
  if style then engine.applyRevLimiter = style end
  if cutStyle == "pop" then
    engine.instantAfterFireCoef = max(stock.instantAfterFireCoef or 0, popInstantFire)
    engine.sustainedAfterFireCoef = max(stock.sustainedAfterFireCoef or 0, popSustainedFire)
  end
  if not engine.isTempRevLimiterActive then engine:resetTempRevLimiter() end
end

return M
