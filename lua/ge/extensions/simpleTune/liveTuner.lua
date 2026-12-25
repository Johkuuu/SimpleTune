-- SimpleTune: shared by the tuners whose settings are plain numbers (tireTuner.lua,
-- chassisTuner.lua, bodyTuner.lua). Holds the settings of every vehicle and sends them to it.
-- Settings are setting name -> number. Nil means stock.

local M = {}

local vehicleConfig = require("simpleTune/vehicleConfig")

local sendInterval = 0.1 -- seconds; dragging a slider changes the value every frame

-- options:
--   infoKey               the part of the vehicle's info this tuner needs
--   getRanges(info, settings) returns setting name -> {min, max, stock}
--   send(settings)        sends the settings to the current vehicle
--   onNewInfo(tune, info) optional; called when a known vehicle was rebuilt
function M.new(options)
  local tuner = {}
  local tunes = {} -- vehicleId -> {model, info, settings}, plus what vehicleConfig.remember notes
  local hasChanges = false
  local sendTimer = 0

  local function getActiveTune()
    local state = simpleTune_bridge.getState()
    return state.info and state.info[options.infoKey] and tunes[state.vehicleId] or nil
  end

  -- Nil without a vehicle. Made again only when the info or the settings change, as the
  -- window asks every frame. Treat the result as read-only.
  function tuner.getRanges()
    local tune = getActiveTune()
    if not tune then return nil end
    if tune.rangesInfo ~= tune.info or tune.rangesSettings ~= tune.settings then
      tune.ranges = options.getRanges(tune.info, tune.settings)
      tune.rangesInfo, tune.rangesSettings = tune.info, tune.settings
    end
    return tune.ranges
  end

  -- Treat the result as read-only.
  function tuner.getSettings()
    local tune = getActiveTune()
    return tune and tune.settings
  end

  -- Values the vehicle can't have are limited or left out.
  local function sanitize(settings, tune)
    local clean = {}
    -- A range may depend on the other settings, so the new ones decide.
    for name, range in pairs(options.getRanges(tune.info, settings)) do
      local value = tonumber(settings[name])
      if value and value == value then clean[name] = math.min(math.max(value, range.min), range.max) end
    end
    return clean
  end

  function tuner.setAll(settings)
    local tune = getActiveTune()
    if not tune then return end
    tune.settings = sanitize(settings, tune)
    hasChanges = true
  end

  function tuner.change(changes)
    local settings = tuner.getSettings()
    if settings then tuner.setAll(tableMerge(shallowcopy(settings), changes)) end
  end

  function tuner.reset() tuner.setAll({}) end

  -- For any car that was tuned since the game's Lua was started, also one the player is not in. Nil if
  -- it was not. Treat the result as read-only.
  function tuner.getSettingsOf(vehicleId)
    local tune = tunes[vehicleId]
    return tune and tune.settings
  end

  -- Changes the settings of such a car and returns them. They are not sent to it: that is up to the caller.
  function tuner.changeOf(vehicleId, changes)
    local tune = tunes[vehicleId]
    if not tune then return nil end
    tune.settings = sanitize(tableMerge(shallowcopy(tune.settings), changes), tune)
    return tune.settings
  end

  -- The vehicle has just (re)spawned or the player got in.
  function tuner.onSimpleTuneEngineReady(vehicleId, vehicleInfo)
    local info = vehicleInfo[options.infoKey]
    if not info then return end
    local vehicle = getObjectByID(vehicleId)
    local model = vehicle and vehicle.JBeam
    local tune = tunes[vehicleId]
    local isNew = not vehicleConfig.isSameCar(tune, vehicleId) -- another car can get the same ID
    if isNew then
      tune = {model = model, settings = {}}
      tunes[vehicleId] = tune
    elseif options.onNewInfo then
      options.onNewInfo(tune, info)
    end
    tune.info = info
    vehicleConfig.remember(tune, vehicleId)
    -- After a GE Lua reload the car still runs its settings: keep them instead of sending stock.
    -- The same goes for a car that can't be told from the one before (see vehicleConfig.isSameCar).
    local applied = type(vehicleInfo.applied) == "table" and vehicleInfo.applied[options.infoKey]
    if isNew then
      if type(applied) == "table" then tune.settings = sanitize(applied, tune) end
    else
      -- Other parts can change what the car takes (a lighter body, no wing any more), so the
      -- settings kept from before are limited to the new ranges. They are sent to the car below.
      local ok, clean = pcall(sanitize, tune.settings, tune)
      if ok then tune.settings = clean else log("W", "simpleTune", "Could not check the kept settings against the rebuilt car: " .. tostring(clean)) end
    end
    hasChanges = true
  end

  function tuner.onUpdate(dt)
    sendTimer = sendTimer - dt
    if not hasChanges or sendTimer > 0 then return end
    sendTimer = sendInterval
    hasChanges = false
    local settings = tuner.getSettings()
    if settings then options.send(settings) end
  end

  function tuner.onVehicleDestroyed(vehicleId) tunes[vehicleId] = nil end

  -- A car the player picks in its place gets the same ID, but not its settings.
  function tuner.onVehicleReplaced(vehicleId)
    if not vehicleConfig.isPutBack(tunes[vehicleId], vehicleId) then tunes[vehicleId] = nil end
  end

  return tuner
end

return M
