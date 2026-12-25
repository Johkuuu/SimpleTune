-- SimpleTune: tuning settings (Quick Tune tab and the sliders on the Drivetrain tab).
-- Responsibility: hold the settings of every tuned vehicle and send them to it.
-- What they do to the engine is up to lua/vehicle/simpleTune/.
--
-- Settings: power (1 = stock), revLimit (RPM), revDrop (RPM the revs fall after a
-- limiter cut), turboPSI, superchargerPSI, indestructible, exhaust ("straight" is the
-- straight pipe sound of the Parts & Boost tab). Drivetrain: gearing (1 = stock,
-- higher = more top speed), gear1, gear2... (own ratio of a gear, see gearRatios.lua),
-- rearPower (share from 0 to 1). The Launch & Boost page: launch, launchRPM, boostGear1,
-- boostGear2... (see launchSettings.lua). Electric cars only have
-- power, indestructible, rearPower and regen (1 = stock). Nil means stock.

local M = {}

local gearRatios = require("simpleTune/gearRatios")
local launchSettings = require("simpleTune/launchSettings")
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

local drivetrainSettings = {gearing = true, rearPower = true} -- the gears' own ratios belong here too

local logTag = "simpleTune"

local tunes = {} -- vehicleId -> {model, engineKey, gearKey, info, settings}, plus what vehicleConfig.remember notes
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
  local driveline = not stock.isElectric and stock.driveline or nil -- electric cars keep their gears
  local hasGearing = driveline and driveline.speedPerRPM
  local stockDrop = math.max(tonumber(stock.revDrop) or 0, 0)
  local ranges = {
    gearing = hasGearing and {min = minGearing, max = maxGearing} or nil,
    rearPower = stock.rearPower and {min = minRearPower, max = maxRearPower, stock = stock.rearPower} or nil,
    power = not stock.isPowerFixed and {min = minPower, max = maxPower} or nil,
    regen = stock.isElectric and regenRange or nil,
    revLimit = stock.revLimit and {min = math.min(minRevLimit, stock.revLimit * slowEngineRange), max = math.max(maxRevLimit, stock.revLimit)} or nil,
    revDrop = stock.revLimit and {min = 0, max = math.max(maxRevDrop, stockDrop), stock = stockDrop} or nil,
    turboPSI = stock.boost and stock.boost.turbo,
    superchargerPSI = stock.boost and stock.boost.supercharger
  }
  if not stock.isElectric then launchSettings.addRanges(ranges, stock) end
  return gearRatios.addRanges(ranges, driveline)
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
  local clean, ranges = newSettings(), getRangesFor(tune)
  for name, range in pairs(ranges) do
    local value = tonumber(settings[name])
    if value and value == value then clean[name] = clamp(value, range.min, range.max) end
  end
  gearRatios.dropStock(clean, tune.info.stock.driveline)
  launchSettings.finish(clean, settings, ranges)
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

local function isForDrivetrain(name)
  return drivetrainSettings[name] or gearRatios.isGear(name)
end

-- Takes over the engine settings and leaves the drivetrain as it is.
local function setEngine(settings)
  local current = getSettings()
  if not current then return end
  local result = {}
  for name, value in pairs(settings) do
    if not isForDrivetrain(name) then result[name] = value end
  end
  for name, value in pairs(current) do
    if isForDrivetrain(name) then result[name] = value end
  end
  setAll(result)
end

-- Takes over the settings of the Quick Tune page only. The exhaust belongs to the parts and
-- launch control to its own page, so they stay.
local function setQuickTune(settings)
  local result = {}
  for name, value in pairs(settings) do
    if name ~= "exhaust" and not launchSettings.isOne(name) then result[name] = value end
  end
  for name, value in pairs(getSettings() or {}) do
    if name == "exhaust" or launchSettings.isOne(name) then result[name] = value end
  end
  setEngine(result)
end

local function resetEngine()
  setQuickTune(newSettings())
end

local function resetLaunch()
  local settings = getSettings()
  if settings then setAll(launchSettings.without(settings)) end
end

local function resetDrivetrain()
  local settings = getSettings()
  if not settings then return end
  local result = {}
  for name, value in pairs(settings) do
    if not isForDrivetrain(name) then result[name] = value end
  end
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
  local model, engineKey, gearKey = vehicle and vehicle.JBeam, getEngineKey(info), gearRatios.getKey(info.stock.driveline)
  local tune = tunes[vehicleId]
  local isNew = not vehicleConfig.isSameCar(tune, vehicleId) -- another car can get the same ID
  if isNew then
    tune = {model = model, settings = newSettings()}
    tunes[vehicleId] = tune
  elseif tune.engineKey ~= engineKey then
    tune.settings.revLimit, tune.settings.revDrop, tune.settings.launchRPM = nil, nil, nil
    tune.settings.turboPSI, tune.settings.superchargerPSI = nil, nil
  end
  -- Ratios belong to one gearbox, another one starts from its own.
  if not isNew and tune.gearKey ~= gearKey then tune.settings = gearRatios.without(tune.settings) end
  tune.info, tune.engineKey, tune.gearKey = info, engineKey, gearKey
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

local function onVehicleDestroyed(vehicleId) tunes[vehicleId] = nil end

-- A car the player picks in its place gets the same ID, and it is stock even if it is the same
-- configuration again.
local function onVehicleReplaced(vehicleId)
  if not vehicleConfig.isPutBack(tunes[vehicleId], vehicleId) then tunes[vehicleId] = nil end
end

M.onSimpleTuneEngineReady = onSimpleTuneEngineReady
M.onUpdate = onUpdate
M.onVehicleReplaced = onVehicleReplaced
M.onVehicleDestroyed = onVehicleDestroyed

M.getSettings = getSettings
M.getRanges = getRanges
M.setAll = setAll
M.change = change
M.setEngine = setEngine
M.setQuickTune = setQuickTune
M.resetEngine = resetEngine
M.resetLaunch = resetLaunch
M.resetDrivetrain = resetDrivetrain

return M
