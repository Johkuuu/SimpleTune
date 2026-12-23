-- SimpleTune: steering parts and wheel alignment of the current vehicle.
-- Alignment values are part of the car's config, like in the game's own tuning menu,
-- so changing them rebuilds the car.
--
-- A car's configuration can come with alignment values of its own, a drift car for
-- example. They are remembered in the mod's config entry before the first change
-- (originalAlignment: setting name -> value), and "stock" means those.

local M = {}

M.dependencies = {"simpleTune_bridge"}

local alignment = require("simpleTune/steering/alignment")
local vehicleConfig = require("simpleTune/vehicleConfig")
local group = require("simpleTune/parts/partGroup").new("steering")

local logTag = "simpleTune"

local view         -- {vehicleId, settings, originals}, nil if the car has to be read again
local pending = {} -- setting name -> value the player has set but the car doesn't have yet

local function getView()
  local vehicleId = simpleTune_bridge.getState().vehicleId
  if not vehicleId then return {settings = {}} end
  if not view or view.vehicleId ~= vehicleId then
    local ok, result = pcall(alignment.read, vehicleId)
    if not ok then log("E", logTag, "Could not read the wheel alignment: " .. tostring(result)) end
    local originals = vehicleConfig.getEntry(vehicleId).originalAlignment
    view, pending = {vehicleId = vehicleId, settings = ok and result or {}, originals = originals}, {}
  end
  return view
end

-- What the settings are right now, as setting name -> value.
local function getCurrentValues()
  local values = {}
  for _, setting in ipairs(getView().settings) do values[setting.name] = setting.value end
  return values
end

-- originals: what to remember in the car's config, nil to forget it.
-- Returns whether the rebuild was started.
local function rebuild(vehicleId, vars, originals)
  view, pending = nil, {}
  local ok, err = pcall(function()
    local entry = vehicleConfig.getEntry(vehicleId)
    entry.originalAlignment = originals
    vehicleConfig.save(vehicleId, entry, nil, vars)
  end)
  if not ok then log("E", logTag, "Could not change the wheel alignment: " .. tostring(err)) end
  return ok
end

-- See steering/alignment.lua. Treat the result as read-only.
function M.getAlignment() return getView().settings end

-- The value of a setting as the player left it.
function M.getValue(setting)
  return pending[setting.name] or setting.value
end

-- Nothing happens to the car until commit().
function M.setValue(setting, value)
  pending[setting.name] = value
end

-- Rebuilds the car with the values set since the last time, if there are any. The window
-- calls this on every frame the mouse is up, also while the Steering page is not on show:
-- see mainWindow.lua.
function M.commit()
  if not next(pending) then return end
  local current = getView() -- drops what was set for another car
  local values = pending
  pending = {} -- before anything can fail, so that a failure is not tried again on every frame
  for _, setting in ipairs(current.settings) do -- a slider can end where it started
    if alignment.isSameValue(values[setting.name], setting.value) then values[setting.name] = nil end
  end
  if not current.vehicleId or not next(values) then return end
  log("I", logTag, "Changing the wheel alignment")
  local originals = current.originals or getCurrentValues()
  rebuild(current.vehicleId, alignment.merge(current.vehicleId, current.settings, values), originals)
end

-- A setting of a suspension that was fitted later has no remembered value, so its
-- own stock value counts.
function M.hasAlignmentChanges()
  local current = getView()
  if not current.originals then return next(pending) ~= nil end
  for _, setting in ipairs(current.settings) do
    if M.getValue(setting) ~= (current.originals[setting.name] or setting.stock) then return true end
  end
  return false
end

-- Back to what the car had before the first change.
function M.resetAlignment()
  local current = getView()
  log("I", logTag, "Restoring the stock wheel alignment")
  rebuild(current.vehicleId, alignment.merge(current.vehicleId, current.settings, current.originals or {}, true), nil)
end

-- For builds.lua, which changes the alignment through getVarsWith: what to remember
-- in the config entry it is about to save.
function M.getOriginals()
  return getView().originals or getCurrentValues()
end

-- For a saved build: setting name -> value, only those that differ from the part's own value.
function M.getAlignmentValues()
  local values = {}
  for _, setting in ipairs(getView().settings) do
    if setting.value ~= setting.stock then values[setting.name] = setting.value end
  end
  return values
end

-- The config variables for a build that is about to be fitted. A value only gets into
-- the car through a setting the car has right now, limited to that setting's range. The
-- build's parts can bring settings this car doesn't have yet, or other ranges for the ones
-- it has. Nothing is known about those before the rebuild, so a value without a setting is
-- left out here, however sensible it looks: see finishAlignment.
function M.getVarsWith(vehicleId, values)
  local settings = getView().settings
  local known, own = {}, {}
  for _, setting in ipairs(settings) do known[setting.name] = true end
  for name, value in pairs(type(values) == "table" and values or {}) do
    value = tonumber(value)
    if known[name] and value and value == value and math.abs(value) ~= math.huge then own[name] = value end
  end
  local vars = alignment.merge(vehicleId, settings, own, true)
  -- Left over from a suspension that is not fitted now.
  for _, name in ipairs(tableKeys(vars)) do
    if not known[name] and alignment.isAlignmentName(name) then vars[name] = nil end
  end
  return vars
end

-- The second half of getVarsWith, for when the build's parts are in the car: every setting
-- they brought is listed now, each with its real range. The build's values are limited
-- again, this time for the parts that are really fitted, and a value no fitted part has a
-- setting for is dropped. Rebuilds the car once more if that changes anything.
-- Returns whether it does.
function M.finishAlignment(vehicleId, values)
  local vars = M.getVarsWith(vehicleId, values)
  if alignment.isSameVars(vars, vehicleConfig.getVars(vehicleId)) then return false end
  log("I", logTag, "Setting the wheel alignment for the parts that are fitted now")
  return rebuild(vehicleId, vars, getView().originals)
end

function M.onSimpleTuneEngineReady()
  group.invalidate()
  view, pending = nil, {}
end

M.getSlots = group.getSlots
M.hasChanges = group.hasChanges
M.fit = group.fit
M.restoreOriginals = group.restoreOriginals

return M
