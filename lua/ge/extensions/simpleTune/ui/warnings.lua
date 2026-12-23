-- SimpleTune: warnings that tell the player before the engine breaks, not after.

local M = {}

local widgets = require("simpleTune/ui/widgets")

-- Returns true if there was something to say.
function M.drawBroken(state)
  if not state.live or not state.live.isBroken then return false end
  local isElectric = state.info and state.info.deviceType == "electricMotor"
  widgets.status("error", isElectric and "A motor is broken." or "The engine is broken.", "Reset the vehicle to repair it.")
  return true
end

local function isProtected()
  local settings = simpleTune_tuner.getSettings()
  return not settings or settings.indestructible
end

-- A number of the engine as the car sent it, nil if it is missing: a warning that can't
-- be worked out is left out.
local function getStockNumber(state, name)
  local stock = state.info and state.info.stock
  return type(stock) == "table" and widgets.finite(stock[name]) or nil
end

local torqueEndings = {} -- advice -> end of the torque warning, made once

-- advice is added to the end, for example what to do about it.
function M.drawTorque(state, advice)
  local rating = getStockNumber(state, "torqueRating")
  local highestTorque = state.result and widgets.finite(state.result.highestTorque)
  if isProtected() or not rating or not highestTorque or rating <= 0 or highestTorque <= rating then return end
  advice = advice or ""
  torqueEndings[advice] = torqueEndings[advice] or " and may break." .. advice
  widgets.status("warning", "Too much torque:", widgets.unitText("torqueWarning", "torque", rating, false,
    "this engine is built for ", torqueEndings[advice]))
end

local revsWarning = {} -- {rpm, text}, the last text shown
local sameRPM = 1 -- the car's figures can be a hair off after the way through rad/s

-- Also for a car that comes with such a limit, for example with a race ECU.
function M.drawRevs(state)
  local physicalRPM = getStockNumber(state, "physicalRPM")
  if isProtected() or not physicalRPM then return end
  local limit = widgets.finite(simpleTune_tuner.getSettings().revLimit) or getStockNumber(state, "revLimit") or 0
  if limit <= physicalRPM + sameRPM then return end
  if physicalRPM ~= revsWarning.rpm then
    revsWarning.rpm = physicalRPM
    revsWarning.text = string.format("this engine is built for %.0f RPM and may break.", physicalRPM)
  end
  widgets.status("warning", "Too many revs:", revsWarning.text)
end

return M
