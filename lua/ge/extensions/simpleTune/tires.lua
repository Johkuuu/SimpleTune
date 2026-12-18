-- SimpleTune: wheels and tires of the current vehicle.

local M = {}

M.dependencies = {"simpleTune_bridge"}

local carParts = require("simpleTune/parts/carParts")
local group = require("simpleTune/parts/partGroup").new("tires")
local tireTypes = require("simpleTune/tires/tireTypes")

local logTag = "simpleTune"

local types      -- see tires/tireTypes.lua
local typesSlots -- the slots the types were read for

-- The tire types that fit the current vehicle, an empty list if there are none.
local function getTypes()
  local slots = group.getSlots()
  if not slots then return {} end
  if typesSlots ~= slots then
    typesSlots = slots
    local ok, result = pcall(function()
      return tireTypes.read(carParts.getIoCtx(simpleTune_bridge.getState().vehicleId), slots)
    end)
    if not ok then log("E", logTag, "Could not read the tire types: " .. tostring(result)) end
    types = ok and result or {}
  end
  return types
end

local function isTypeFitted(tireType)
  for _, fit in ipairs(tireType.fits) do
    if fit.option.part ~= fit.slot.chosen then return false end
  end
  return true
end

M.onSimpleTuneEngineReady = group.invalidate

M.getSlots = group.getSlots
M.hasChanges = group.hasChanges
M.fit = group.fit
M.restoreOriginals = group.restoreOriginals

M.getTypes = getTypes
M.isTypeFitted = isTypeFitted
M.fitType = function(tireType) group.fitAll(tireType.label .. " tires", tireType.fits) end

return M
