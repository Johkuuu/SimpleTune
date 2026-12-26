-- SimpleTune (vehicle side): applies a complete set of tuning settings.
-- Responsibility: run the tuning modules in the right order and report the result.

local M = {}

local logTag = "simpleTune"

local torqueCurve = require("simpleTune/torqueCurve")
local revLimiter = require("simpleTune/revLimiter")
local boost = require("simpleTune/boost")
local gearBoost = require("simpleTune/gearBoost")
local launchControl = require("simpleTune/launchControl")
local clutches = require("simpleTune/clutches")
local shiftPoints = require("simpleTune/shiftPoints")
local durability = require("simpleTune/durability")
local exhaustFlow = require("simpleTune/exhaustFlow")
local exhaustSound = require("simpleTune/exhaustSound")
local exhaustTurbo = require("simpleTune/exhaustTurbo")
local driveline = require("simpleTune/driveline")
local gearing = require("simpleTune/gearing")
local powerSplit = require("simpleTune/powerSplit")
local peaks = require("simpleTune/peaks")

local engine   -- nil if this vehicle can't be tuned
local stockPeaks
local drivelineInfo
local settings -- last settings received
local isPending = false
local usable = {} -- module name -> true; a module that failed is left out from then on
local stopped = {} -- module name -> true; failed while the car ran and was undone, so a reset tries it again

-- One of these that can't read the engine only costs its own feature. The torque curve has more that hangs on
-- it, see init and applyAll.
local extraModules = {revLimiter = revLimiter, boost = boost, gearBoost = gearBoost, launchControl = launchControl, clutches = clutches,
  shiftPoints = shiftPoints, durability = durability}

local function disable(name, where, err)
  usable[name] = false
  log("W", logTag, string.format("%s is switched off for this vehicle (%s): %s", name, where, tostring(err)))
end

-- What each module that runs every frame has changed on the car. The turbo's part of the
-- straight pipe is only applied together with the exhaust sound, so it goes with it.
local cleanups = {durability = {durability.cleanup}, launchControl = {launchControl.cleanup},
  exhaustSound = {exhaustSound.cleanup, exhaustTurbo.cleanup}}

-- A module that fails while the car runs must not leave its changes behind: they are undone
-- first, each on its own, and the rest of the tune is applied again without the module.
local function stop(name, err)
  for _, cleanup in ipairs(cleanups[name]) do
    local ok, cleanupError = pcall(cleanup)
    if not ok then log("E", logTag, string.format("Could not undo the changes of %s: %s", name, tostring(cleanupError))) end
  end
  disable(name, "update", err)
  stopped[name] = true
  isPending = isPending or settings ~= nil
end

-- For a module that finds that the car itself has changed something.
local function applyAgain()
  isPending = isPending or settings ~= nil
end

-- Must run before anything is changed, because the modules remember the stock values.
function M.init(device)
  if not device or device.type ~= "combustionEngine" then return end
  usable, stopped = {}, {}
  -- Without the torque curve there is no power setting and no output to show. The rest still works.
  local hasCurve, curveError = pcall(function()
    stockPeaks = peaks.measure(device)
    torqueCurve.init(device)
  end)
  usable.torqueCurve = hasCurve
  if not hasCurve then
    stockPeaks = {}
    disable("torqueCurve", "init", curveError)
  end
  for name, module in pairs(extraModules) do
    local ok, err = pcall(module.init, device, applyAgain)
    usable[name] = ok
    if not ok then disable(name, "init", err) end
  end
  engine = device
  local hasExhaust, exhaustError = pcall(function()
    exhaustFlow.init(device)
    exhaustTurbo.init(device)
    exhaustSound.init(device)
  end)
  usable.exhaustSound = hasExhaust
  if not hasExhaust then log("W", logTag, "Could not read the exhaust: " .. tostring(exhaustError)) end

  -- The engine can be tuned even if an unusual drivetrain can't be read.
  local ok, err = pcall(function()
    drivelineInfo = driveline.getInfo()
    gearing.init()
    powerSplit.init()
  end)
  if not ok then
    drivelineInfo = nil
    log("W", logTag, "Could not read the drivetrain: " .. tostring(err))
  end
end

function M.isSupported()
  return engine ~= nil
end

local applyFailed

-- Each part of the tune is applied on its own, so one that fails doesn't leave the
-- parts after it on their old values.
local function step(name, apply, ...)
  local ok, err = pcall(apply, ...)
  if ok then return end
  applyFailed = true
  log("E", logTag, string.format("Could not apply the tune (%s): %s", name, tostring(err)))
end

-- Returns false if any part of the tune could not be applied.
local function applyAll()
  applyFailed = false
  local isStraight = usable.exhaustSound and settings.exhaust == "straight" and exhaustSound.isSupported()
  if usable.durability then step("durability", durability.apply, settings.indestructible == true) end
  if usable.launchControl then step("launch control", launchControl.apply, settings) end -- before the rev limiter, see there
  if usable.revLimiter then step("rev limiter", revLimiter.apply, settings.revLimit, settings.revDrop) end
  if usable.exhaustSound then
    step("exhaust sound", exhaustSound.apply, settings.exhaust) -- after the rev limiter, which resets the popping
    step("exhaust and turbo", function() exhaustTurbo.apply(isStraight, exhaustFlow.getRelief()) end)
  end
  if usable.boost then step("boost", boost.apply, settings.turboPSI, settings.superchargerPSI, engine.maxRPM) end
  if usable.gearBoost then step("boost per gear", gearBoost.apply, settings, usable.boost and boost.getTurboOffset() or 0) end
  if usable.torqueCurve then
    step("torque curve", torqueCurve.apply, settings.power or 1, engine.maxRPM, isStraight and exhaustFlow.getChange or nil)
    if usable.clutches then step("clutches", function() clutches.apply(torqueCurve.getTorqueRatio()) end) end
  end
  step("gearing", gearing.apply, settings)
  step("power split", powerSplit.apply, settings.rearPower)
  if usable.shiftPoints then step("shift points", shiftPoints.apply, engine, engine.maxRPM) end
  if usable.torqueCurve then step("torque display", function() engine:sendTorqueData(engine.torqueData) end) end -- the game's torque curve app
  return not applyFailed
end

-- Safety limits on this side too, so that the car doesn't rely on its caller. The GE side
-- (tuner.lua) has the real ranges, which are narrower.
local limits = {power = {0.5, 3}, revLimit = {500, 20000}, revDrop = {0, 5000}, gearing = {0.6, 1.6}, rearPower = {0.1, 0.9},
  launchRPM = {500, 20000}}

local function limited(newSettings)
  local clean = shallowcopy(type(newSettings) == "table" and newSettings or {})
  for name, range in pairs(limits) do
    local value = tonumber(clean[name])
    clean[name] = value and value == value and math.min(math.max(value, range[1]), range[2]) or nil
  end
  -- Boost has its own range per turbo and supercharger (see boost.lua); here it only has to be a number.
  -- The same goes for the ratios and the boost of single gears (see gearing.lua and gearBoost.lua).
  for _, name in ipairs({"turboPSI", "superchargerPSI"}) do
    local value = tonumber(clean[name])
    clean[name] = value and value == value and value or nil
  end
  return clean
end

-- Settings are applied on the next frame, so several changes at once cost nothing extra.
function M.apply(newSettings)
  settings = limited(newSettings)
  isPending = engine ~= nil
end

function M.onReset()
  if not engine or not settings then return end
  -- The modules that were stopped are back at stock, so they get a new try.
  for name in pairs(stopped) do usable[name] = true end
  stopped = {}
  exhaustTurbo.onReset()
  launchControl.cleanup()
  if usable.boost then
    local ok, err = pcall(boost.onReset)
    if not ok then disable("boost", "reset", err) end
  end
  isPending = true
end

-- Returns true when new settings have just been applied.
function M.update(dt)
  if not engine then return false end
  -- These run every frame, so one that fails is switched off instead of failing forever.
  if usable.durability then
    local ok, err = pcall(durability.update)
    if not ok then stop("durability", err) end
  end
  if usable.exhaustSound then
    local ok, err = pcall(exhaustSound.update, dt)
    if not ok then stop("exhaustSound", err) end
  end
  if usable.launchControl then
    local ok, err = pcall(launchControl.update, dt)
    if not ok then stop("launchControl", err) end
  end
  if not isPending then return false end

  isPending = false
  local ok, result = pcall(applyAll)
  if not ok then log("E", logTag, "Could not apply the tune: " .. tostring(result)) end
  return ok -- the result is reported even if a part failed, so the window shows what the engine has now
end

-- What the engine is like untouched, for the limits of the controls.
function M.getStockInfo()
  if not engine then return nil end
  -- Without the durability module nothing has changed the engine's own limits.
  local physicalRPM, torqueRating = engine.maxPhysicalAV * 30 / math.pi, engine.maxTorqueRating
  if usable.durability then physicalRPM, torqueRating = durability.getLimits() end
  local boostRanges = usable.boost and boost.getRanges() or {}
  if boostRanges.turbo then boostRanges.turbo.isPerGear = usable.gearBoost and gearBoost.isSupported() end
  return {
    isPowerFixed = not usable.torqueCurve, -- there is no power setting
    power = stockPeaks.power, torque = stockPeaks.torque, nitrousPower = stockPeaks.nitrousPower, curve = stockPeaks.curve,
    revLimit = usable.revLimiter and revLimiter.getStockLimit() or nil,
    revDrop = usable.revLimiter and revLimiter.getStockDrop() or nil,
    physicalRPM = physicalRPM, torqueRating = torqueRating, boost = boostRanges,
    launch = usable.launchControl and launchControl.getInfo() or nil,
    driveline = drivelineInfo, rearPower = powerSplit.getStock(),
    hasExhaustSound = usable.exhaustSound == true and exhaustSound.isSupported()
  }
end

function M.getResult()
  local result = usable.torqueCurve and peaks.measure(engine) or {}
  result.maxRPM = engine.maxRPM
  return result
end

return M
