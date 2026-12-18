-- SimpleTune: the units numbers are shown in.
-- Responsibility: know which unit each kind of value is shown in (the game's own unit
-- settings, unless the player chose another one on the Settings page) and convert to it.
-- Values are always kept in the mod's own units; only what is shown changes:
--   pressure  psi        power   bhp (mechanical hp, what the game's engine simulation uses)
--   torque    Nm         weight  kg
--   length    m, and m/s for speeds
--   temperature  degrees Celsius

local M = {}

local userSettings = require("simpleTune/userSettings")

local gameChoice = "game"
local settingPrefix = "unit_"

-- Every kind: its title, the game setting it follows and its units. factor turns the
-- mod's own unit into this one (plus offset, for temperatures), step is the smallest
-- change a slider makes in it.
local kinds = {
  {id = "pressure", title = "Pressure", gameSetting = "uiUnitPressure", units = {
    {id = "psi", label = "psi", factor = 1, decimals = 1, step = 0.1},
    {id = "bar", label = "bar", factor = 0.0689476, decimals = 2, step = 0.01},
    {id = "kPa", label = "kPa", factor = 6.89476, decimals = 0, step = 1},
    {id = "inHg", label = "inHg", factor = 2.03602, decimals = 1, step = 0.1}}},
  {id = "power", title = "Power", gameSetting = "uiUnitPower", units = {
    {id = "hp", label = "hp", factor = 1.01387, decimals = 0, step = 1},
    {id = "bhp", label = "bhp", factor = 1, decimals = 0, step = 1},
    {id = "kw", label = "kW", factor = 0.7457, decimals = 0, step = 1}}},
  {id = "torque", title = "Torque", gameSetting = "uiUnitTorque", units = {
    {id = "metric", label = "Nm", factor = 1, decimals = 0, step = 1},
    {id = "imperial", label = "lb-ft", factor = 0.737562, decimals = 0, step = 1}}},
  {id = "weight", title = "Weight", gameSetting = "uiUnitWeight", units = {
    {id = "kg", label = "kg", factor = 1, decimals = 0, step = 1},
    {id = "lb", label = "lb", factor = 2.20462, decimals = 0, step = 1}}},
  {id = "temperature", title = "Temperature", gameSetting = "uiUnitTemperature", units = {
    {id = "c", label = "°C", factor = 1, decimals = 0, step = 1},
    {id = "f", label = "°F", factor = 1.8, offset = 32, decimals = 0, step = 1},
    {id = "k", label = "K", factor = 1, offset = 273.15, decimals = 0, step = 1}}},
  {id = "length", title = "Length and speed", gameSetting = "uiUnitLength", units = {
    {id = "metric", label = "cm", name = "Metric", factor = 100, decimals = 0, step = 1, speedLabel = "km/h", speedFactor = 3.6},
    {id = "imperial", label = "in", name = "Imperial", factor = 39.3701, decimals = 1, step = 0.1, speedLabel = "mph", speedFactor = 2.23694}}}
}

local byId = {} -- kind id -> kind
local revision = 0 -- raised whenever a unit changes, so that cached texts can be made again

for _, kind in ipairs(kinds) do
  byId[kind.id] = kind
  for _, unit in ipairs(kind.units) do
    unit.offset = unit.offset or 0
    unit.format = "%." .. unit.decimals .. "f " .. unit.label
    unit.signedFormat = "%+." .. unit.decimals .. "f " .. unit.label
    unit.option = {id = unit.id, label = (unit.name or unit.label) .. "##" .. kind.id}
  end
end

local function findUnit(kind, id)
  for _, unit in ipairs(kind.units) do
    if unit.id == id then return unit end
  end
end

local function readGameUnit(kind)
  local ok, id = pcall(settings.getValue, kind.gameSetting)
  if not ok then log("W", "simpleTune", "Could not read the game's unit setting " .. kind.gameSetting .. ": " .. tostring(id)) end
  return ok and findUnit(kind, id) or kind.units[1]
end

-- Works out every kind's unit. A kind without a saved choice follows the game.
local function refresh()
  for _, kind in ipairs(kinds) do
    local saved = userSettings.get(settingPrefix .. kind.id)
    local savedUnit = saved and findUnit(kind, saved)
    kind.gameUnit = readGameUnit(kind)
    kind.followsGame = not savedUnit
    kind.unit = savedUnit or kind.gameUnit
    kind.choice = kind.unit.id
    if not kind.options then
      kind.options = {}
      for _, unit in ipairs(kind.units) do table.insert(kind.options, unit.option) end
    end
  end
  revision = revision + 1
end

local function getKind(id)
  if not kinds[1].unit then refresh() end
  return byId[id] or error("unknown kind of unit: " .. tostring(id))
end

-- The unit a kind is shown in now: {label, factor, format, signedFormat, step, ...}.
function M.get(kindId)
  return getKind(kindId).unit
end

-- A number that changes whenever any unit does.
function M.revision()
  if not kinds[1].unit then refresh() end
  return revision
end

-- A value in the mod's own unit, as a number in the shown unit.
function M.toShown(kindId, value)
  local unit = getKind(kindId).unit
  return value * unit.factor + unit.offset
end

-- A number in the shown unit back in the mod's own unit, rounded to the unit's step.
function M.fromShown(kindId, shown)
  local unit = getKind(kindId).unit
  return (math.floor(shown / unit.step + 0.5) * unit.step - unit.offset) / unit.factor
end

-- A value in the mod's own unit as text with its unit. Makes a new text, so callers
-- that draw every frame keep it until the value or the revision changes.
function M.text(kindId, value, signed)
  local unit = getKind(kindId).unit
  return string.format(signed and unit.signedFormat or unit.format, value * unit.factor + unit.offset)
end

-- A speed in m/s as a number and its unit.
function M.speed(metersPerSecond)
  local unit = getKind("length").unit
  return metersPerSecond * unit.speedFactor, unit.speedLabel
end

-- For the Settings page: the list of kinds, each with title, options, choice (the id of
-- the unit in use), gameUnit (the one the game's options set) and followsGame.
function M.getKinds()
  if not kinds[1].unit then refresh() end
  return kinds
end

-- choiceId: a unit's id, or "game" to follow the game's own setting. Choosing the unit
-- the game uses also follows the game, so the choice changes with the game's options.
function M.setChoice(kindId, choiceId)
  local kind = getKind(kindId)
  if choiceId ~= gameChoice and not findUnit(kind, choiceId) then return end
  local override = choiceId ~= gameChoice and choiceId ~= kind.gameUnit.id and choiceId or nil
  userSettings.set(settingPrefix .. kind.id, override)
  refresh()
end

function M.isAllGame()
  for _, kind in ipairs(M.getKinds()) do
    if not kind.followsGame then return false end
  end
  return true
end

M.gameChoice = gameChoice

-- The player changed the game's options, which may include its units.
M.onSettingsChanged = refresh
M.onExtensionLoaded = refresh

return M
