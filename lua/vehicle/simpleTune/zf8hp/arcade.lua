-- SimpleTune (vehicle side): the game's "arcade" gearbox mode for the 8HP.
-- Responsibility: in arcade mode the game picks D, R and N by itself and the brake key
-- drives backwards. This does the same as the game's own automatic gearbox, so the
-- 8HP behaves like any other automatic car there.

local M = {}

local abs, max = math.abs, math.max

-- The brake drives backwards in reverse. Returns throttle, brake and whether they swapped.
function M.swapInputs(throttle, brake, gearIndex, avgAV)
  if (gearIndex < 0 and avgAV <= 0.8) or (gearIndex <= 0 and avgAV < -1) then
    return brake, throttle, true
  end
  return throttle, brake, false
end

-- logic: the shift logic module (timer, timerConstants, gearboxHandling, smoothedValues,
-- inputValues). Returns the selector position to change to (or nil) and the brake to use.
function M.choosePosition(logic, position, gearIndex, throttle, brake, forwardPosition, hasPark)
  if abs(gearIndex) > 1 or logic.timer.neutralSelectionDelayTimer > 0 then return nil, brake end
  local smoothed, handling = logic.smoothedValues, logic.gearboxHandling
  local isStill = abs(smoothed.avgAV) < handling.arcadeAutoBrakeAVThreshold
  local wanted

  if position ~= "P" and isStill and throttle <= 0 then
    brake = max(brake, handling.arcadeAutoBrakeAmount)
  end
  if position ~= "N" and isStill and smoothed.throttle <= 0 then
    wanted = "N"
  else
    if smoothed.throttleInput > 0 and logic.inputValues.throttle > 0 and smoothed.brakeInput <= 0
      and smoothed.avgAV > -1 and gearIndex < 1 then
      wanted = forwardPosition
    end
    if smoothed.brakeInput > 0.1 and logic.inputValues.brake > 0 and smoothed.throttleInput <= 0
      and smoothed.avgAV <= 0.15 and gearIndex > -1 then
      wanted = "R"
    end
  end

  -- With the engine off the car stands in P, or in N without a P.
  local offPosition = hasPark and "P" or "N"
  if electrics.values.ignitionLevel ~= 2 and position ~= offPosition then wanted = offPosition end

  if wanted and wanted ~= "N" then logic.timer.neutralSelectionDelayTimer = logic.timerConstants.neutralSelectionDelay end
  if wanted == position then wanted = nil end
  return wanted, brake
end

return M
