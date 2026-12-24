-- SimpleTune: what happens if the physics of a tuned car blow up.
-- Responsibility: put the car's body weight back to stock and tell the player.
--
-- The game resets a car whose physics became unstable, and deletes it if that happens again within
-- a second. A body that is too light for its springs would do just that. nodeLoads.lua keeps the
-- weight away from there, but no rule covers every car of every mod.

local M = {}

M.dependencies = {"simpleTune_bridge", "simpleTune_bodyTuner"}

local logTag = "simpleTune"
local messageTime = 15 -- seconds

local stockWeight = {weight = 1, balance = 0}

-- Returns true if the car the player is in runs with another body weight than stock.
local function hasOtherWeight(vehicleId)
  if simpleTune_bridge.getState().vehicleId ~= vehicleId then return false end
  local settings = simpleTune_bodyTuner.getSettings()
  return settings ~= nil and ((settings.weight or 1) ~= 1 or (settings.balance or 0) ~= 0)
end

-- Raised by the game before it resets the car.
local function onInstabilityDetected(vehicleId)
  local ok, err = pcall(function()
    if not hasOtherWeight(vehicleId) then return end
    simpleTune_bodyTuner.change(stockWeight)
    -- The tuner sends its settings with the next frame, which could be too late.
    simpleTune_bridge.applyBody(simpleTune_bodyTuner.getSettings())
    log("W", logTag, "The physics became unstable. Body weight and balance are back to stock.")
    ui_message("SimpleTune: the car's physics became unstable, so its body weight and balance are back to stock.",
      messageTime, "simpleTunePhysics", "warning")
  end)
  if not ok then log("E", logTag, "Could not put the body weight back to stock: " .. tostring(err)) end
end

M.onInstabilityDetected = onInstabilityDetected

return M
