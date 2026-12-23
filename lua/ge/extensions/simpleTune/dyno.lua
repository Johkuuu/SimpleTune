-- SimpleTune: the curves the Dyno page can compare.
-- Responsibility: check the curves the car sends, and remember the two that are gone from
-- the car by the time they are needed: the one of the car as it came, before SimpleTune
-- changed its engine, and the one the player has kept. Also collect what the engine really
-- makes when the player drives at full throttle (see lua/vehicle/simpleTune/dynoRun.lua).
--
-- A curve as used here: {rpm, torque, power (lists; Nm and hp), count, name,
-- peakPower, peakPowerRPM, peakTorque, peakTorqueRPM}.
-- A run: {torque, power (step -> the last value at that step's RPM), step, peakPower, peakTorque}.

local M = {}

M.dependencies = {"simpleTune_bridge"}

local vehicleConfig = require("simpleTune/vehicleConfig")

local logTag = "simpleTune"
local hpPerNmRPM = math.pi / 30 / 745.7 -- mechanical horsepower (bhp), as the rest of the mod uses
local mostPoints, highestRPM, highestTorque = 400, 100000, 1000000 -- more than this is no engine

local runStep = 50 -- RPM between two points of a run

local originals = {} -- vehicleId -> the curve of the car as it came
local run, runResult -- the drive at full throttle and the car's result it belongs to
local kept -- the curve the player has kept; it stays when the car is changed
local checked = setmetatable({}, {__mode = "k"}) -- curve as the car sent it -> curve, or false if it is no use

local function isBetween(value, lowest, highest)
  return type(value) == "number" and value >= lowest and value <= highest
end

-- The car's numbers come as text and any of them can be missing, so a point without both of
-- its numbers is left out.
local function check(sent)
  local curve = {rpm = {}, torque = {}, power = {}, count = 0, peakPower = 0, peakTorque = 0}
  if type(sent.rpm) ~= "table" or type(sent.torque) ~= "table" then return false end
  local last = -1
  for i = 1, mostPoints do
    local rpm, torque = sent.rpm[i], sent.torque[i]
    if isBetween(rpm, last + 0.001, highestRPM) and isBetween(torque, 0, highestTorque) then
      local n, power = curve.count + 1, torque * rpm * hpPerNmRPM
      curve.rpm[n], curve.torque[n], curve.power[n], curve.count, last = rpm, torque, power, n, rpm
      if power > curve.peakPower then curve.peakPower, curve.peakPowerRPM = power, rpm end
      if torque > curve.peakTorque then curve.peakTorque, curve.peakTorqueRPM = torque, rpm end
    end
  end
  return curve.count > 1 and curve.peakPower > 0 and curve
end

-- sent: a result or the stock info of the car (see bridge.lua). Returns nil without a usable curve.
local function getCurve(sent, name)
  local raw = type(sent) == "table" and sent.curve
  if type(raw) ~= "table" then return nil end
  if checked[raw] == nil then
    checked[raw] = check(raw)
    if checked[raw] then checked[raw].name = tostring(name) end
  end
  return checked[raw] or nil
end

-- True if SimpleTune has changed nothing on the car that is built into it.
local function isAsItCame(vehicleId)
  local entry = vehicleConfig.getEntry(vehicleId)
  return not entry.engine and next(entry.kits or {}) == nil and next(entry.originalParts or {}) == nil
end

-- The engine as it is now, with everything that is fitted and set.
function M.getNow(state)
  local info = state.info
  return info and (getCurve(state.result, info.displayName) or getCurve(info.stock, info.displayName))
end

-- The engine as it is fitted now, with the sliders at stock.
function M.getUntuned(state)
  return state.info and getCurve(state.info.stock, state.info.displayName)
end

-- The car as it came. Nil if it already had a swapped engine or other parts when it was loaded.
function M.getOriginal(state)
  return state.vehicleId and originals[state.vehicleId]
end

function M.getKept() return kept end

-- What the engine has made at full throttle since it was last changed. Nil before that.
function M.getRun(state)
  return state.result and runResult == state.result and run or nil
end

local function addToRun(rpm, torque)
  if not isBetween(rpm, 1, highestRPM) or not isBetween(torque, 0, highestTorque) then return end
  local place, power = math.floor(rpm / runStep + 0.5), torque * rpm * hpPerNmRPM
  run.torque[place], run.power[place] = torque, power
  run.peakTorque, run.peakPower = math.max(run.peakTorque, torque), math.max(run.peakPower, power)
end

-- sent.run: rpm, torque, rpm, torque...
function M.onSimpleTuneLive(vehicleId, sent)
  local points, state = type(sent) == "table" and sent.run, simpleTune_bridge.getState()
  if type(points) ~= "table" or vehicleId ~= state.vehicleId or not state.result then return end
  if runResult ~= state.result then
    run, runResult = {torque = {}, power = {}, step = runStep, peakPower = 0, peakTorque = 0}, state.result
  end
  for i = 1, math.min(#points, mostPoints), 2 do addToRun(points[i], points[i + 1]) end
end

-- A copy, because it also names the car: the player can compare it with another one later.
function M.keep(state)
  local now = M.getNow(state)
  if not now then return end
  kept = shallowcopy(now)
  kept.name = string.format("%s, %s", now.name, tostring(state.info.vehicleName))
end

-- The first report of a car is the one before any change. Later ones come after a rebuild.
function M.onSimpleTuneEngineReady(vehicleId, info)
  if originals[vehicleId] then return end
  local ok, untouched = pcall(isAsItCame, vehicleId)
  if not ok then log("W", logTag, "Could not read the car's config for the dyno page: " .. tostring(untouched)) end
  if ok and untouched then originals[vehicleId] = getCurve(info.stock, info.displayName) end
end

-- Another car can get the same ID.
local function forget(vehicleId) originals[vehicleId] = nil end
M.onVehicleReplaced = forget
M.onVehicleDestroyed = forget

-- Through a reload of the game's Lua (Ctrl+L).
function M.onSerialize() return {originals = originals, kept = kept} end

function M.onDeserialized(data)
  if type(data) ~= "table" then return end
  originals, kept = type(data.originals) == "table" and data.originals or {}, data.kept
end

return M
