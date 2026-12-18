-- SimpleTune (vehicle side): which gear the 8HP wants to be in.
-- Responsibility: the shift map. Like the real gearbox control it works from road
-- speed (output shaft speed) and pedal, through the engine speed each gear would give.
-- It only decides; shiftControl.lua makes the shift.

local M = {}

local min, max, abs = math.min, math.max, math.abs

local bestShift = require("simpleTune/zf8hp/bestShift")

local engine, gearbox, params

function M.init(engineDevice, gearboxDevice, paramTable)
  engine, gearbox, params = engineDevice, gearboxDevice, paramTable
  bestShift.init(engineDevice, gearboxDevice, paramTable)
end

function M.update(dt)
  bestShift.update(dt)
end

-- Engine speed (rad/s) the gear gives at this output shaft speed. Rolling against the
-- gear (a spin, rolling back in D) counts as standing still.
local function gearAV(gear, outAV)
  return max(outAV * (gearbox.gearRatios[gear] or 0), 0)
end
M.gearAV = gearAV

local function blend(from, to, share)
  return from + (to - from) * min(max(share, 0), 1)
end

-- Pedal share between light driving (0) and full acceleration (1).
local function pedalShare(pedal)
  return ((pedal - 0.1) / (params.fullPedal - 0.1))
end

-- Up and down shift lines (rad/s) for one gear, before they are matched to the
-- neighbouring gears. aggression (0..1) is the game's estimate of how hard the car is
-- driven; the 8HP adapts its D map the same way.
local function rawLines(mode, gear, pedal, brake, aggression)
  local idleAV, limitAV = engine.idleAV or 0, engine.maxAV
  local fullUp = bestShift.get(gear)
  local share = max(pedalShare(pedal), 0) ^ 1.5
  local up, down
  if mode == "S" then
    local s = params.schedule.S
    up = blend(limitAV * s.upLimit, fullUp, share)
    down = blend(limitAV * s.downLimit, limitAV * s.downFullLimit, share)
  else
    local d = params.schedule.D
    local lightUp = max(idleAV * d.upIdle, d.upMinRPM * math.pi / 30)
    lightUp = blend(lightUp, limitAV * d.sportyUpLimit, aggression * d.sportyShare)
    up = blend(lightUp, fullUp, share)
    down = blend(idleAV * d.downIdle, limitAV * d.downFullLimit, share)
  end
  down = down + brake * params.brakeDownshift * limitAV * (mode == "S" and 2 or 1)
  return min(up, limitAV * params.limitShare), down
end

-- Up and down shift lines (rad/s) for one gear. A gear's down line always sits a
-- margin below where the upshift into it lands the engine, so a shift never undoes
-- itself (the real shift map has the same hysteresis between its lines).
function M.getLines(mode, gear, pedal, brake, aggression)
  local up, down = rawLines(mode, gear, pedal, brake, aggression)
  local ratios = gearbox.gearRatios
  if gear > 1 and ratios[gear - 1] and ratios[gear - 1] > 0 then
    local lowerUp = rawLines(mode, gear - 1, pedal, brake, aggression)
    down = min(down, lowerUp * ratios[gear] / ratios[gear - 1] / params.upshiftMargin)
  end
  return up, min(down, up / params.upshiftMargin)
end

-- The lowest gear that still keeps the engine below maxAV, for kickdown and for
-- picking a gear when D is selected while rolling.
function M.lowestUsable(outAV, maxAV)
  for gear = 1, gearbox.maxGearIndex do
    if gearAV(gear, outAV) <= maxAV then return gear end
  end
  return gearbox.maxGearIndex
end

-- Whether the engine is at its rev limit (the game's limiter, or within a hair of it).
local function atLimit(av)
  return (engine.revLimiterActive and not engine.isTempRevLimiterActive) or av >= engine.maxAV * 0.99
end
M.atLimit = atLimit

local function wantsUp(c, gear, upAV)
  if gear >= gearbox.maxGearIndex then return false end
  local av = gearAV(gear, c.outAV)
  if av < upAV and not (gear == c.gear and c.limitTime > 0) then return false end
  local nextAV = gearAV(gear + 1, c.outAV)
  local _, nextDown = M.getLines(c.mode, gear + 1, c.pedal, c.brake, c.aggression)
  return nextAV > nextDown and nextAV >= (engine.idleAV or 0) * 1.1
end

local function upshiftAllowed(c)
  if c.brake > 0.05 then return false end
  -- Sitting on the rev limit, the gearbox shifts up whatever else holds the gear.
  if c.limitTime >= params.limitHold then return true end
  if not c.slipUp or c.liftHold > 0 or c.pedalRising then return false end
  if abs(c.sideAccel) > params.corneringAccel[c.mode] then return false end -- holds the gear in a corner
  return c.timeInGear >= params.minGearTime[c.mode]
end

-- c: {mode = "D"|"S", gear, pedal, rawPedal, brake, aggression, outAV, timeInGear,
--     slipUp, slipDown, sideAccel, limitTime (seconds at the rev limit), pedalRising, liftHold (seconds
--     left of the hold after a quick lift of the pedal)}. Returns the gear to be in, and the lines used.
function M.pickAutomatic(c)
  local gear = c.gear
  local upAV, downAV = M.getLines(c.mode, gear, c.pedal, c.brake, c.aggression)
  local safeAV = engine.maxAV * params.downshiftLimitShare.auto

  if c.rawPedal >= params.kickdownPedal and c.slipDown then
    -- Several gears at once if need be, but never so low that it would shift straight back up.
    for target = 1, gear - 1 do
      if gearAV(target, c.outAV) <= bestShift.get(target) * params.kickdownMargin then return target, upAV, downAV end
    end
  end

  -- While the pedal is still going down the gearbox waits, so one press gives one shift.
  if c.slipDown and gearAV(gear, c.outAV) < downAV and not (c.pedalRising and c.brake <= 0.05) then
    local target = gear
    while target > 1 do
      local lowerAV = gearAV(target - 1, c.outAV)
      local lowerUp = M.getLines(c.mode, target - 1, c.pedal, c.brake, c.aggression)
      if lowerAV > min(lowerUp * params.downshiftMargin, safeAV) then break end
      target = target - 1
      if lowerAV >= downAV then break end
    end
    if target < gear then return target, upAV, downAV end
  end

  if upshiftAllowed(c) then
    local target = gear
    while wantsUp(c, target, upAV) do
      target = target + 1
      upAV, downAV = M.getLines(c.mode, target, c.pedal, c.brake, c.aggression)
    end
    return target, upAV, downAV
  end
  return gear, upAV, downAV
end

-- Manual mode: the driver's gear, except that the gearbox still shifts up at the rev
-- limit and down near idle, as the real one does [BMW]. Kickdown does nothing here.
function M.pickManual(c, wanted)
  local gear = wanted
  if c.limitTime >= params.limitHold and gear < gearbox.maxGearIndex and c.brake <= 0 then
    gear = gear + 1
  elseif gear > 1 and gearAV(gear, c.outAV) < (engine.idleAV or 0) * params.manualMinRPMIdle and c.slipDown then
    gear = gear - 1
  end
  return gear
end

-- Whether a gear the driver asks for would over-rev the engine.
function M.wouldOverRev(gear, outAV)
  return gearAV(gear, outAV) > engine.maxAV * params.downshiftLimitShare.manual
end

return M
