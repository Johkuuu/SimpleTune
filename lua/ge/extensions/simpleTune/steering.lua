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
local function rebuild(vehicleId, vars, originals)
  view, pending = nil, {}
  local ok, err = pcall(function()
    local entry = vehicleConfig.getEntry(vehicleId)
    entry.originalAlignment = originals
    vehicleConfig.save(vehicleId, entry, nil, vars)
  end)
  if not ok then log("E", logTag, "Could not change the wheel alignment: " .. tostring(err)) end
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

-- Rebuilds the car with the values set since the last time, if there are any.
function M.commit()
  if not next(pending) then return end
  local current = getView()
  log("I", logTag, "Changing the wheel alignment")
  local originals = current.originals or getCurrentValues()
  rebuild(current.vehicleId, alignment.merge(current.vehicleId, current.settings, pending), originals)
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

-- The config variables for a build that is about to be fitted. Settings the car has
-- now are limited to their range. The build's parts can bring settings this car
-- doesn't have yet: those are passed on if they look like a tuning variable and hold a
-- finite number, and the game skips the ones its new parts don't have. Their range is not
-- known before the rebuild, so a hand-edited value outside it is limited only to finite.
function M.getVarsWith(vehicleId, values)
  local settings = getView().settings
  local known, own, others = {}, {}, {}
  for _, setting in ipairs(settings) do known[setting.name] = true end
  for name, value in pairs(type(values) == "table" and values or {}) do
    value = tonumber(value)
    if type(name) == "string" and value and value == value and math.abs(value) ~= math.huge then
      if known[name] then own[name] = value
      elseif name:match("^%$[%w_]+$") then others[name] = value end
    end
  end
  local vars = alignment.merge(vehicleId, settings, own, true)
  -- Left over from a suspension that is not fitted now. The build may bring it back.
  for _, name in ipairs(tableKeys(vars)) do
    if not known[name] and alignment.isAlignmentName(name) then vars[name] = nil end
  end
  for name, value in pairs(others) do vars[name] = value end
  return vars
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
