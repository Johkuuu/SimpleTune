-- SimpleTune: the two curves of the Dyno page.
-- Responsibility: choose the curve of the engine as it is now and the one to compare it with,
-- and remember the car as it came, before SimpleTune changed its engine: that curve is gone
-- from the car by the time it is needed. A curve is described in dynoCurves.lua.

local M = {}

M.dependencies = {"simpleTune_bridge"}

local dynoCurves = require("simpleTune/dynoCurves")
local vehicleConfig = require("simpleTune/vehicleConfig")

local logTag = "simpleTune"
local originals = {} -- vehicleId -> the curve of the car as it came
local compared = {} -- {now, before, isSame}: the last two curves compared, as the page asks on every frame

-- True if SimpleTune has changed nothing on the car that is built into it.
local function isAsItCame(vehicleId)
  local entry = vehicleConfig.getEntry(vehicleId)
  return not entry.engine and next(entry.kits or {}) == nil and next(entry.originalParts or {}) == nil
end

-- The engine as it is now, with everything that is fitted and set.
function M.getNow(state)
  return dynoCurves.get(state.result) or dynoCurves.get(state.info and state.info.stock)
end

-- What to compare it with. Returns the curve of the car as it came and true. If the car already
-- had other parts when it was loaded, nobody knows that curve: then it is the one of the engine
-- as it is fitted now, with the sliders at stock, and false. Returns nil while it is the same as now.
function M.getBefore(state)
  local now, original = M.getNow(state), state.vehicleId and originals[state.vehicleId]
  local before = original or dynoCurves.get(state.info and state.info.stock)
  if not now or not before then return nil end
  if compared.now ~= now or compared.before ~= before then
    compared.now, compared.before, compared.isSame = now, before, dynoCurves.isSame(now, before)
  end
  if compared.isSame then return nil end
  return before, original ~= nil
end

-- The first report of a car is the one before any change. Later ones come after a rebuild.
function M.onSimpleTuneEngineReady(vehicleId, info)
  if originals[vehicleId] then return end
  local ok, untouched = pcall(isAsItCame, vehicleId)
  if not ok then log("W", logTag, "Could not read the car's config for the dyno page: " .. tostring(untouched)) end
  if ok and untouched then originals[vehicleId] = dynoCurves.get(info.stock) end
end

-- Another car can get the same ID.
local function forget(vehicleId) originals[vehicleId] = nil end
M.onVehicleReplaced = forget
M.onVehicleDestroyed = forget

-- Through a reload of the game's Lua (Ctrl+L).
function M.onSerialize() return {originals = originals} end

function M.onDeserialized(data)
  if type(data) == "table" then originals = type(data.originals) == "table" and data.originals or {} end
end

return M
