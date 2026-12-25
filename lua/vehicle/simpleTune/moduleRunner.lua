-- SimpleTune (vehicle side): runs a group of modules that change the car while driving.
-- Responsibility: pass the settings on to the modules, also after a reset.
--
-- A module has init(), getInfo() and apply(settings, isSettled), and may have update(dt, isSettled),
-- which is called every frame once the car has settings. isSettled is false for a second or so after
-- a spawn or reset, as long as the game is still putting the car together.
-- Its "limits" say which settings it takes, see settingLimits.lua. They can depend on the car, so
-- they are read after init().

local M = {}

local settingLimits = require("simpleTune/settingLimits")

local logTag = "simpleTune"
local shortestSettleTime = 1.5 -- seconds
local settleMargin = 0.2
-- For isSettled. The clock also runs in a pause, and the game's own time can jump ahead right after a
-- rebuild, so both have to pass.
local startSeconds = 1
local longestFrame = 0.05 -- seconds, a longer frame counts as this much

-- The game tightens each spring and torsion bar over its own time after a spawn or reset.
local function findSettleTime()
  local longest = 0
  local function add(time)
    if type(time) == "number" and time > longest and time < math.huge then longest = time end
  end
  for _, beam in pairs(v.data.beams or {}) do add(beam.beamPrecompressionTime) end
  for _, bar in pairs(v.data.torsionbars or {}) do add(bar.precompressionTime) end
  return math.max(shortestSettleTime, longest + settleMargin)
end

-- modules: name -> module
function M.new(modules)
  local runner = {}
  local settings       -- last settings received, without those the car can't take
  local limits = {}    -- of all modules together
  local isPending = false
  local settleTimer = 0 -- seconds until the settings are applied once more
  local startTime, age = 0, 0 -- since the last spawn or reset: os.clock() then, seconds of the game's time
  local broken = {}    -- names of modules that raised an error -> the function it happened in
  local settleTime = shortestSettleTime
  local updaters = {}  -- list of {name, update}, so that the frame loop creates nothing
  for name, module in pairs(modules) do
    if module.update then table.insert(updaters, {name, module.update}) end
  end

  local function reportBroken(name, functionName, err)
    broken[name] = functionName
    log("E", logTag, string.format("Module '%s' failed in %s: %s", name, functionName, tostring(err)))
  end

  -- One broken module must not stop the others.
  local function callAll(functionName, ...)
    local results = {}
    for name, module in pairs(modules) do
      if module[functionName] and not broken[name] then
        local ok, result = pcall(module[functionName], ...)
        if not ok then
          reportBroken(name, functionName, result)
        elseif result then
          table.insert(results, result)
        end
      end
    end
    return results
  end

  -- Must run before anything is changed.
  function runner.init()
    startTime, age = os.clock(), 0
    callAll("init")
    for _, module in pairs(modules) do tableMerge(limits, module.limits or {}) end
    local ok, time = pcall(findSettleTime)
    if ok then
      settleTime = time
    else
      log("W", logTag, "Could not work out how long the car takes to settle: " .. tostring(time))
    end
  end

  -- Returns what all modules report, in one table.
  function runner.getInfo()
    local info = {}
    for _, part in ipairs(callAll("getInfo")) do tableMerge(info, part) end
    return info
  end

  -- After a spawn or reset the game tightens some springs over a second or so and would
  -- overwrite the settings, so they are always applied a second time once that is over.
  local function schedule()
    isPending = settings ~= nil
    if isPending then settleTimer = settleTime end
  end

  -- Settings are applied on the next frame. An untouched vehicle is left alone.
  function runner.apply(newSettings)
    newSettings = settingLimits.clean(newSettings, limits)
    if settings or not tableIsEmpty(newSettings) then settings = newSettings end
    schedule()
  end

  -- A reset puts the car back to stock, so a module that failed on the way gets a new try. One
  -- that could not read the car at the start stays off.
  function runner.onReset()
    for name, functionName in pairs(broken) do
      if functionName == "apply" or functionName == "update" then broken[name] = nil end
    end
    startTime, age = os.clock(), 0
    schedule()
  end

  function runner.update(dt)
    if age < startSeconds then age = age + math.min(dt, longestFrame) end
    if not settings then return end
    local isSettled = age >= startSeconds and os.clock() - startTime >= startSeconds
    if settleTimer > 0 then
      settleTimer = settleTimer - dt
      isPending = isPending or settleTimer <= 0
    end
    if isPending then
      isPending = false
      callAll("apply", settings, isSettled)
    end
    for i = 1, #updaters do
      local updater = updaters[i]
      if not broken[updater[1]] then
        local ok, err = pcall(updater[2], dt, isSettled)
        if not ok then reportBroken(updater[1], "update", err) end
      end
    end
  end

  return runner
end

return M
