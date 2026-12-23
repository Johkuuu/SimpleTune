-- SimpleTune: the car's own wheel alignment settings (toe, camber, caster and so on).
-- Responsibility: list what the game offers for the fitted suspension, each with the
-- game's own limits, and write new values into the car's config.
--
-- Setting: {name, label, kind, axle, min, max, stock, value, minShown, maxShown, unit}.
-- min can be above max: the game then counts the other way round.

local M = {}

local vehicleConfig = require("simpleTune/vehicleConfig")

-- A setting is of the first kind with a matching word in the game's title or name.
-- Also the order on screen.
local kinds = {
  {id = "trim", words = {"trim", "steer_center"}, label = "steering trim"},
  {id = "toe", words = {"toe"}, label = "toe"},
  {id = "camber", words = {"camber"}, label = "camber"},
  {id = "caster", words = {"caster"}, label = "caster"},
  {id = "ackermann", words = {"ackerman"}, label = "Ackermann"},
  {id = "trackWidth", words = {"track width", "trackwidth"}, label = "track width"},
  {id = "trackBar", words = {"track bar", "trackbar"}, label = "track bar"}
}
local otherKind = {id = "other"}
local axleNames = {front = "Front ", rear = "Rear "}
local axleOrder = {front = 1, rear = 2}
local storedPrecision = 1e-8 -- relative; the game's serialize() writes numbers with "%.10g"

local function findKind(variable)
  local text = (tostring(variable.title) .. " " .. variable.name):lower()
  for order, kind in ipairs(kinds) do
    for _, word in ipairs(kind.words) do
      if text:find(word, 1, true) then return kind, order end
    end
  end
  return otherKind, #kinds + 1
end

-- The game marks the axle in the name: "$toe_FR", "$camber_R", "$caster_F3", "$toe_SFA".
local function findAxle(variable)
  for token in variable.name:gmatch("[^_$]+") do
    if token:match("^F[LR]?%d*$") or token == "SFA" then return "front" end
    if token:match("^R[LR]?%d*$") then return "rear" end
  end
  local place = tostring(variable.subCategory or ""):lower()
  return place:find("front", 1, true) and "front" or place:find("rear", 1, true) and "rear" or nil
end

local function isAlignment(variable)
  if type(variable) ~= "table" or variable.type ~= "range" or variable.hideInUI then return false end
  if type(variable.min) ~= "number" or type(variable.max) ~= "number" or variable.min == variable.max then return false end
  local category = tostring(variable.category or ""):lower()
  return category:find("alignment", 1, true) ~= nil or category:find("steering", 1, true) ~= nil
end

local function describe(variable, usedLabels)
  local kind, order = findKind(variable)
  local axle = findAxle(variable)
  local title = tostring(variable.title or variable.name)
  local label = (axleNames[axle] or "") .. (kind.label or title:gsub(" [Aa]djust$", ""):lower())
  if usedLabels[label] then label = (axleNames[axle] or "") .. title:gsub(" [Aa]djust$", ""):lower() end
  usedLabels[label] = true
  local minShown, maxShown = variable.minDis, variable.maxDis
  if type(minShown) ~= "number" or type(maxShown) ~= "number" or minShown == maxShown then minShown, maxShown = -100, 100 end
  local stock = type(variable.default) == "number" and variable.default or variable.min
  return {
    name = variable.name, label = label, kind = kind.id, axle = axle, order = order * 10 + (axleOrder[axle] or 3),
    min = variable.min, max = variable.max, stock = stock, value = tonumber(variable.val) or stock,
    minShown = minShown, maxShown = maxShown, unit = type(variable.unit) == "string" and variable.unit or "%"
  }
end

-- For a config variable that the car's parts don't know right now, so only its name can tell.
function M.isAlignmentName(name)
  return findKind({name = name}) ~= otherKind
end

-- Returns the list of settings, sorted for the screen. Empty if the car has none.
function M.read(vehicleId)
  local data = core_vehicle_manager.getVehicleData(vehicleId)
  local variables = data and data.vdata and data.vdata.variables or {}
  local found, settings, usedLabels = {}, {}, {}
  for _, variable in pairs(variables) do
    if isAlignment(variable) and type(variable.name) == "string" then table.insert(found, variable) end
  end
  table.sort(found, function(a, b) return a.name < b.name end) -- so that labels don't depend on chance
  for _, variable in ipairs(found) do table.insert(settings, describe(variable, usedLabels)) end
  table.sort(settings, function(a, b)
    if a.order ~= b.order then return a.order < b.order end
    return a.name < b.name
  end)
  return settings
end

-- What the slider shows for a value, and back. The game shows most as -100 to 100 %.
function M.toShown(setting, value)
  return setting.minShown + (value - setting.min) / (setting.max - setting.min) * (setting.maxShown - setting.minShown)
end

function M.fromShown(setting, shown)
  local value = setting.min + (shown - setting.minShown) / (setting.maxShown - setting.minShown) * (setting.max - setting.min)
  return math.min(math.max(value, math.min(setting.min, setting.max)), math.max(setting.min, setting.max))
end

-- Are two values the same for the car? The game stores a number with ten digits when it
-- rebuilds a car, so a value that went through a rebuild can differ a little from the one
-- that was asked for.
function M.isSameValue(a, b)
  if type(a) ~= "number" or type(b) ~= "number" then return a == b end
  return math.abs(a - b) <= storedPrecision * math.max(1, math.abs(a), math.abs(b))
end

-- The same for two sets of config variables.
function M.isSameVars(a, b)
  for name, value in pairs(a) do
    if not M.isSameValue(value, b[name]) then return false end
  end
  for name in pairs(b) do
    if a[name] == nil then return false end
  end
  return true
end

-- values: setting name -> value; settings: the list from read(). A stock value is taken
-- out of the config, so the car follows the part's own value again. With replace, every
-- listed setting that has no value goes back to stock. Returns the config's new variables.
function M.merge(vehicleId, settings, values, replace)
  local vars = vehicleConfig.getVars(vehicleId)
  for _, setting in ipairs(settings) do
    local value = tonumber(values[setting.name])
    if value then
      value = math.min(math.max(value, math.min(setting.min, setting.max)), math.max(setting.min, setting.max))
      vars[setting.name] = value ~= setting.stock and value or nil
    elseif replace then
      vars[setting.name] = nil
    end
  end
  return vars
end

return M
