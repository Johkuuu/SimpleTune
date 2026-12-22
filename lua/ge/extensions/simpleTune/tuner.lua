-- SimpleTune: tuning settings (Quick Tune tab and the sliders on the Drivetrain tab).
-- Responsibility: hold the settings of every tuned vehicle and send them to it.
-- What they do to the engine is up to lua/vehicle/simpleTune/.
--
-- Settings: power (1 = stock), revLimit (RPM), revDrop (RPM the revs fall after a
-- limiter cut), turboPSI, superchargerPSI, indestructible, exhaust ("straight" is the
-- straight pipe sound of the Parts & Boost tab). Drivetrain: gearing (1 = stock,
-- higher = more top speed), rearPower (share from 0 to 1). Electric cars only have
-- power, indestructible, rearPower and regen (1 = stock). Nil means stock.

local M = {}

local vehicleConfig = require("simpleTune/vehicleConfig")

M.dependencies = {"simpleTune_bridge"}

local sendInterval = 0.1 -- seconds; dragging a slider changes the value every frame
local minPower, maxPower = 0.5, 3
local minRevLimit, maxRevLimit = 4000, 12000
local minGearing, maxGearing = 0.6, 1.6
local minRearPower, maxRearPower = 0.1, 0.9
local regenRange = {min = 0, max = 2, stock = 1}
local slowEngineRange = 0.6 -- trucks rev below 4000 RPM, so let them go down to 60% of stock
local maxRevDrop = 1500

local drivetrainSettings = {"gearing", "rearPower"}

local logTag = "simpleTune"

local tunes = {} -- vehicleId -> {model, engineKey, info, settings}, plus what vehicleConfig.remember notes
local hasChanges = false
local sendTimer = 0

local function newSettings()
  return {power = 1, indestructible = false}
end

local function clamp(value, minimum, maximum)
  return math.min(math.max(value, minimum), maximum)
end

local function getActiveTune()
  local state = simpleTune_bridge.getState()
  local tune = state.vehicleId and tunes[state.vehicleId]
  return state.info and state.info.stock and tune or nil
end

-- Limits of the controls for a tune's engine.
local function getRangesFor(tune)
  local stock = tune.info.stock
  local hasGearing = stock.driveline and stock.driveline.speedPerRPM
  local stockDrop = math.max(tonumber(stock.revDrop) or 0, 0)
  return {
    gearing = hasGearing and {min = minGearing, max = maxGearing} or nil,
    rearPower = stock.rearPower and {min = minRearPower, max = maxRearPower, stock = stock.rearPower} or nil,
    power = {min = minPower, max = maxPower},
    regen = stock.isElectric and regenRange or nil,
    revLimit = stock.revLimit and {min = math.min(minRevLimit, stock.revLimit * slowEngineRange), max = math.max(maxRevLimit, stock.revLimit)} or nil,
    revDrop = stock.revLimit and {min = 0, max = math.max(maxRevDrop, stockDrop), stock = stockDrop} or nil,
    turboPSI = stock.boost and stock.boost.turbo,
    superchargerPSI = stock.boost and stock.boost.supercharger
  }
end

-- Limits of the controls for the current engine. Made again only when the engine info
-- changes, as the window asks every frame. Treat the result as read-only.
local function getRanges()
  local tune = getActiveTune()
  if not tune then return nil end
  if tune.rangesInfo ~= tune.info then tune.ranges, tune.rangesInfo = getRangesFor(tune), tune.info end
  return tune.ranges
end

-- Makes any set of settings safe for a tune's engine, for example one saved
-- with another car.
local function sanitize(settings, tune)
  local clean = newSettings()
  for name, range in pairs(getRangesFor(tune)) do
    local value = tonumber(settings[name])
    if value and value == value then clean[name] = clamp(value, range.min, range.max) end
  end
  clean.indestructible = settings.indestructible == true
  if settings.exhaust == "straight" and tune.info.stock.hasExhaustSound then clean.exhaust = "straight" end
  return clean
end

-- nil if the current vehicle can't be tuned. Treat the result as read-only.
local function getSettings()
  local tune = getActiveTune()
  return tune and tune.settings
end

local function setAll(settings)
  local tune = getActiveTune()
  if not tune then return end
  tune.settings = sanitize(settings, tune)
  hasChanges = true
end

-- Changes only the given settings.
local function change(changes)
  local settings = getSettings()
  if settings then setAll(tableMerge(shallowcopy(settings), changes)) end
end

-- Takes over the engine settings and leaves the drivetrain as it is.
local function setEngine(settings)
  local current = getSettings()
  if not current then return end
  local result = shallowcopy(settings)
  for _, name in ipairs(drivetrainSettings) do result[name] = current[name] end
  setAll(result)
end

-- The exhaust belongs to the parts, so it stays.
local function resetEngine()
  local settings, current = newSettings(), getSettings()
  settings.exhaust = current and current.exhaust
  setEngine(settings)
end

local function resetDrivetrain()
  local settings = getSettings()
  if not settings then return end
  local result = shallowcopy(settings)
  for _, name in ipairs(drivetrainSettings) do result[name] = nil end
  setAll(result)
end

-- Rev limit and boost belong to one engine, the rest can follow to the next one.
local function getEngineKey(info)
  local boost = info.stock.boost or {}
  return table.concat({tostring(info.partName), info.swap and info.swap.id or "", info.stock.revLimit or "",
    boost.turbo and boost.turbo.stock or "", boost.supercharger and boost.supercharger.stock or ""}, "|")
end

-- The vehicle has just (re)spawned or the player got in.
local function onSimpleTuneEngineReady(vehicleId, info)
  if not info.stock then return end
  local vehicle = getObjectByID(vehicleId)
  local model, engineKey = vehicle and vehicle.JBeam, getEngineKey(info)
  local tune = tunes[vehicleId]
  local isNew = not vehicleConfig.isSameCar(tune, vehicleId) -- another car can get the same ID
  if isNew then
    tune = {model = model, settings = newSettings()}
    tunes[vehicleId] = tune
  elseif tune.engineKey ~= engineKey then
    tune.settings.revLimit, tune.settings.revDrop = nil, nil
    tune.settings.turboPSI, tune.settings.superchargerPSI = nil, nil
  end
  tune.info, tune.engineKey = info, engineKey
  vehicleConfig.remember(tune, vehicleId)
  -- After a GE Lua reload the car still runs its tune: keep it instead of sending stock.
  -- The same goes for a car that can't be told from the one before: what it runs itself is
  -- taken over, not the other car's tune. A new or rebuilt car has a new vehicle Lua, which
  -- has nothing applied yet.
  local applied = type(info.applied) == "table" and info.applied.tune
  if isNew then
    if type(applied) == "table" then tune.settings = sanitize(applied, tune) end
  else
    -- Other parts can change what the car takes (another turbo, no rear drive any more), so the
    -- settings kept from before are limited to the new ranges. They are sent to the car below.
    local ok, clean = pcall(sanitize, tune.settings, tune)
    if ok then tune.settings = clean else log("W", logTag, "Could not check the kept tune against the rebuilt car: " .. tostring(clean)) end
  end
  hasChanges = true
end

local function onUpdate(dt)
  sendTimer = sendTimer - dt
  if not hasChanges or sendTimer > 0 then return end
  sendTimer = sendInterval
  hasChanges = false
  local settings = getSettings()
  if settings then simpleTune_bridge.applyTune(settings) end
end

local function onVehicleDestroyed(vehicleId)
  tunes[vehicleId] = nil
end

M.onSimpleTuneEngineReady = onSimpleTuneEngineReady
M.onUpdate = onUpdate
M.onVehicleDestroyed = onVehicleDestroyed

M.getSettings = getSettings
M.getRanges = getRanges
M.setAll = setAll
M.change = change
M.setEngine = setEngine
M.resetEngine = resetEngine
M.resetDrivetrain = resetDrivetrain

return M
