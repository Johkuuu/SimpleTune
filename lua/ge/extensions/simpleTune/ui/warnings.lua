-- SimpleTune: warnings that tell the player before the engine breaks, not after.

local M = {}

local widgets = require("simpleTune/ui/widgets")

function M.drawBroken(state)
  if not state.live or not state.live.isBroken then return end
  local isElectric = state.info and state.info.deviceType == "electricMotor"
  widgets.status("error", isElectric and "A motor is broken." or "The engine is broken.", "Reset the vehicle to repair it.")
end

local function isProtected()
  local settings = simpleTune_tuner.getSettings()
  return not settings or settings.indestructible
end

local torqueEndings = {} -- advice -> end of the torque warning, made once

-- advice is added to the end, for example what to do about it.
function M.drawTorque(state, advice)
  local rating = state.info.stock.torqueRating
  if isProtected() or not state.result or rating <= 0 or state.result.highestTorque <= rating then return end
  advice = advice or ""
  torqueEndings[advice] = torqueEndings[advice] or " and may break." .. advice
  widgets.status("warning", "Too much torque:", widgets.unitText("torqueWarning", "torque", rating, false,
    "this engine is built for ", torqueEndings[advice]))
end

local revsWarning = {} -- {rpm, text}, the last text shown

function M.drawRevs(state)
  local settings, physicalRPM = simpleTune_tuner.getSettings(), state.info.stock.physicalRPM
  if isProtected() or (settings.revLimit or 0) <= physicalRPM then return end
  if physicalRPM ~= revsWarning.rpm then
    revsWarning.rpm = physicalRPM
    revsWarning.text = string.format("this engine is built for %.0f RPM and may break.", physicalRPM)
  end
  widgets.status("warning", "Too many revs:", revsWarning.text)
end

return M
