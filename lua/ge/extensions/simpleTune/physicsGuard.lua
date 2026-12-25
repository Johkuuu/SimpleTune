-- SimpleTune: what happens if the physics of a tuned car blow up.
-- Responsibility: put the car's body weight back to stock and tell the player. That goes for every
-- car tuned or entered since the game's Lua was started, also one that is parked or driven by the AI by now.
--
-- The game resets a car whose physics became unstable, and deletes it if that happens again within
-- a second. A body that is too light for its springs would do just that. nodeLoads.lua keeps the
-- weight away from there, but no rule covers every car of every mod. Whether the weight was the reason
-- can't be told: a hard crash can do the same. So the message doesn't say it was.

local M = {}

M.dependencies = {"simpleTune_bridge", "simpleTune_bodyTuner"}

local logTag = "simpleTune"
local messageTime = 15 -- seconds

local stockWeight = {weight = 1, balance = 0}

local messages = {
  own = "SimpleTune: the car's physics became unstable. Its body weight and balance are back to stock, in case they were the reason.",
  other = "SimpleTune: the physics of another car you have tuned became unstable. Its body weight and balance are back to stock, in case they were the reason."
}

-- Returns true if the car runs with another body weight than stock.
local function hasOtherWeight(vehicleId)
  local settings = simpleTune_bodyTuner.getSettingsOf(vehicleId)
  return settings ~= nil and ((settings.weight or 1) ~= 1 or (settings.balance or 0) ~= 0)
end

-- Raised by the game before it resets the car.
local function onInstabilityDetected(vehicleId)
  local ok, err = pcall(function()
    if not hasOtherWeight(vehicleId) then return end
    -- Sent at once: the tuner itself would only do it with the next frame, which could be too late,
    -- and only for the car the player is in.
    simpleTune_bridge.applyBody(simpleTune_bodyTuner.changeOf(vehicleId, stockWeight), vehicleId)
    log("W", logTag, string.format("The physics of vehicle %s became unstable. Its body weight and balance are back to stock.", tostring(vehicleId)))
    local isOwn = simpleTune_bridge.getState().vehicleId == vehicleId
    ui_message(isOwn and messages.own or messages.other, messageTime, "simpleTunePhysics", "warning")
  end)
  if not ok then log("E", logTag, "Could not put the body weight back to stock: " .. tostring(err)) end
end

M.onInstabilityDetected = onInstabilityDetected

return M
