-- SimpleTune: warnings that tell the player before the engine breaks, not after.

local M = {}

local widgets = require("simpleTune/ui/widgets")

function M.drawBroken(state)
  if not state.live or not state.live.isBroken then return end
  local isElectric = state.info and state.info.deviceType == "electricMotor"
  widgets.errorText(isElectric and "A motor is broken. Reset the vehicle to repair it."
    or "The engine is broken. Reset the vehicle to repair it.")
end

local function isProtected()
  local settings = simpleTune_tuner.getSettings()
  return not settings or settings.indestructible
end

-- advice is added to the end, for example what to do about it.
function M.drawTorque(state, advice)
  local rating = state.info.stock.torqueRating
  if isProtected() or not state.result or rating <= 0 or state.result.highestTorque <= rating then return end
  widgets.errorText(string.format("Too much torque: this engine is built for %.0f Nm and may break.%s", rating, advice or ""))
end

function M.drawRevs(state)
  local settings, physicalRPM = simpleTune_tuner.getSettings(), state.info.stock.physicalRPM
  if isProtected() or (settings.revLimit or 0) <= physicalRPM then return end
  widgets.errorText(string.format("Too many revs: this engine is built for %.0f RPM and may break.", physicalRPM))
end

return M
