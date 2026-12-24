-- SimpleTune (vehicle side): launch control.
-- Responsibility: hold the engine at the chosen revs while the car stands still with the
-- throttle down and the brake, the handbrake or the clutch pedal holding it back, until the
-- driver lets go of that.
--
-- The game does most of the work: with throttle and brake together its gearbox logic opens the
-- clutch, and its engines have a second rev limiter that the two-step of the drag cars uses
-- too. With the handbrake this module presses the brake for the driver, so that the clutch
-- opens as well. A torque converter has no clutch to open, so the revs end where it stalls.

local M = {}

local min, max, floor, ceil, abs = math.min, math.max, math.floor, math.ceil, math.abs
local rpmToAV = math.pi / 30

local suggestedShare = 0.5 -- of the rev limit
local lowestAboveIdle = 1.3 -- times the idle speed
local step = 50 -- RPM
local pressed = 0.5 -- how far down a pedal counts as pressed; the game opens the clutch from here on
local standing = 2 -- m/s, the same as in the game's gearbox logic
local rolling = 5 -- m/s, the brakes did not hold the car, or it still rolls back in reverse
local longestGearWait = 3 -- seconds, with the time to stop in

local engine
local lowestRPM, suggestedRPM
local launchRPM -- nil while launch control is off
local isHolding = false
local isBraking = false -- brakeOverride is ours
local gearTimer = 0 -- seconds spent waiting for a forward gear
local isReplaced -- the engine's own limiter can't be used for this: it has none, or a soft one
local ownLimiter -- the engine's own function

function M.init(device)
  engine, launchRPM, isHolding, isBraking = nil, nil, false, false
  if not device.setTempRevLimiter or not device.resetTempRevLimiter then return end
  engine, ownLimiter = device, device.applyRevLimiter
  isReplaced = not device.hasRevLimiter or device.revLimiterType == "soft"
  lowestRPM = ceil((device.idleRPM or 800) * lowestAboveIdle / step) * step
  suggestedRPM = max(floor(device.maxRPM * suggestedShare / step + 0.5) * step, lowestRPM)
end

-- For the limits of the slider, nil if this engine can't do it.
function M.getInfo()
  return engine and {min = lowestRPM, stock = suggestedRPM} or nil
end

-- For an engine without a rev limiter of its own. Also for one with a soft limiter: while it
-- holds the revs, the game's one sends the exhaust sound anew in each of its 2000 steps per second.
local function limitRevs(device, engineAV, throttle)
  device.revLimiterActive = engineAV > device.tempRevLimiterAV
  if not device.revLimiterActive then return throttle end
  device.revLimiterWasActiveTimer = 0
  return 0
end

-- Presses the brake (1), keeps the driver's own off it (0) or leaves it to the driver (nil).
-- If something else already does that, it goes first.
local function setBrake(value)
  if value == nil then
    if isBraking then electrics.values.brakeOverride = nil end
    isBraking = false
  elseif isBraking or electrics.values.brakeOverride == nil then
    electrics.values.brakeOverride = value
    isBraking = true
  end
end

local function release()
  setBrake(nil)
  gearTimer = 0
  if not isHolding then return end
  isHolding = false
  if engine.applyRevLimiter == limitRevs then
    engine.applyRevLimiter = ownLimiter
    engine.revLimiterActive = false
  end
  engine:resetTempRevLimiter()
end

local function hold()
  local heldRPM = min(launchRPM, engine.maxRPM) -- the rev limit that is set now can be lower
  if not isHolding then
    isHolding = true
    -- The limiter of revLimiter.lua knows both limits, so it can stay.
    if isReplaced and engine.applyRevLimiter == ownLimiter then engine.applyRevLimiter = limitRevs end
    guihooks.message(string.format("Launch control: %.0f RPM", heldRPM), 2, "vehicle.simpleTune.launch")
  end
  engine:setTempRevLimiter(heldRPM * rpmToAV) -- on every frame, as the car's stability control takes it back
end

-- What the driver holds the car back with: "brake", "handbrake", "clutch" or nil.
local function getHeldBy()
  if (input.brake or 0) > pressed then return "brake" end
  if (electrics.values.parkingbrake or 0) > pressed then return "handbrake" end
  if (input.clutch or 0) > pressed then return "clutch" end
end

-- Whoever holds the brake in the arcade shift mode is in reverse and soon drives backwards. The
-- game only stops the car and picks first gear once the brake is let go and the throttle is down,
-- as the two pedals change places in reverse. So the brake is let go for the moment that takes.
local function findForwardGear(dt)
  if electrics.values.gearboxMode ~= "arcade" or gearTimer > longestGearWait then
    setBrake(nil)
    return
  end
  gearTimer = gearTimer + dt
  setBrake(0)
end

-- Call every frame.
function M.update(dt)
  if not launchRPM then return end
  local values = electrics.values
  local heldBy = (input.throttle or 0) > pressed and getHeldBy()
  local isForward = (values.gearIndex or 0) >= 1
  local speed = abs(values.airspeed or 0)
  if isForward then speed = max(speed, abs(values.wheelspeed or 0)) end -- in reverse the wheels can spin
  if not heldBy or speed > ((isHolding or not isForward) and rolling or standing) or engine.isDisabled then
    release()
  elseif not isForward then
    findForwardGear(dt)
  else
    setBrake(heldBy == "handbrake" and 1 or nil)
    hold()
  end
end

-- settings.launch: true or nil. settings.launchRPM: nil for the suggestion.
-- Call it before the rev limiter is set, which starts from the engine's own values.
function M.apply(settings)
  if not engine then return end
  release()
  launchRPM = settings.launch == true and max(settings.launchRPM or suggestedRPM, lowestRPM) or nil
end

-- "holding", "ready" or nil while launch control is off.
function M.getState()
  return launchRPM and (isHolding and "holding" or "ready") or nil
end

-- After a reset of the car, and to undo everything after an error (see tuning.lua).
function M.cleanup()
  if engine then release() end
end

return M
