-- SimpleTune: the car's own drive modes next to a tune, in both orders: neither may wipe out the
-- other. Also engines and gearboxes with ways of their own: soft limiters, blowers beyond their
-- stock revs, the steps of a CVT and hydraulic suspension. About 4 minutes.

local robot = simpleTuneTest.include("carRobot.lua")

-- Notes what is written last to each front and rear damper, as a share of the stock value, by the
-- mod and by the game. Only their own functions see the stand-in for the vehicle object.
local watchDampers = [==[
  local find, suspension = require("simpleTune/upvalues").find, require("simpleTune/suspension")
  local last, standIn = {}, setmetatable({}, {__index = function(_, name) return function(_, ...) return obj[name](obj, ...) end end})
  function standIn:setBoundedBeamDamp(id, damp, ...)
    local own = v.data.beams[id].beamDamp
    if own and own > 0 then last[id] = damp / own end
    obj:setBoundedBeamDamp(id, damp, ...)
  end
  local env = setmetatable({obj = standIn}, {__index = _G})
  setfenv(find(find(find(suspension.apply, "applyAxle"), "applyDampers"), "applyDamper"), env)
  for _, target in ipairs(controller.getControllersByType("drivingDynamics/actuators/adaptiveDampers")) do
    setfenv(find(find(target.setParameters, "setParameters"), "setDamperMode"), env)
  end
  rawset(_G, "simpleTuneTestDampers", last)]==]

-- The lowest and highest share over the dampers that have a drive mode, each divided by its mode's.
local readDampers = [[
  local low, high, count, modes = math.huge, 0, 0, {}
  local adaptive = require("simpleTune/adaptiveSuspension")
  for id, share in pairs(simpleTuneTestDampers) do
    local mode = adaptive.getDamperMode(id)
    if mode then
      count, modes[mode.beamDampCoef] = count + 1, true
      low, high = math.min(low, share / mode.beamDampCoef), math.max(high, share / mode.beamDampCoef)
    end
  end
  return {low = low, high = high, count = count, modes = tableKeys(modes)}]]

local getModes = [[
  local modes = controller.getController("driveModes")
  return modes and tableKeys(require("simpleTune/upvalues").find(modes.getDriveModeData, "driveModes")) or {}]]

-- What the game's turbo works with, in PSI: offset from the stock boost, and the mode's part of it.
local readBoost = [[
  local find, unit = require("simpleTune/upvalues").find, powertrain.getDevice("mainEngine").turbocharger
  local turbo, modes = find(unit.setWastegateOffset, "turbo"), controller.getController("driveModes")
  local wanted
  for _, setting in pairs(modes and modes.getDriveModeData(modes.getCurrentDriveModeKey()).settings or {}) do
    if setting.type == "turbocharger" then wanted = setting.wastegateOffset end
  end
  return {offset = find(find(unit.setWastegateOffset, "gameSetOffset"), "wastegateOffset") / 6894.757, mode = wanted, stock = turbo.stock, max = turbo.max}]]

local function setMode(t, name)
  t.car(string.format('controller.getController("driveModes").setDriveMode(%q)', name))
  t.sleep(0.3)
end

local function hold(t, seconds)
  t.car('input.event("brake", 1, 2) input.event("throttle", 0, 2)')
  t.sleep(0.3)
  t.car('input.event("throttle", 1, 2)')
  t.sleep(seconds)
end

return {
  {name = "Drive modes: damping", run = function(t)
    for _, car in ipairs({{"etkc", "kc8x_ttsport_plus_DCT"}, {"etk800", "856_ttsport_DCT"}, {"scintilla", "gts"}}) do
      local name = car[1]
      t.spawn(car[1], car[2])
      t.sleep(3)
      t.car(watchDampers)
      simpleTune_chassisTuner.change({dampingFront = 1.5, dampingRear = 1.5})
      t.sleep(0.5)
      for _, mode in ipairs(t.car(getModes)) do
        setMode(t, mode)
        local dampers = t.car(readDampers)
        t.check(name .. ": it has dampers with modes", dampers.count > 0)
        t.near(name .. ", " .. mode .. ": the softest is tuned", dampers.low, 1.5)
        t.near(name .. ", " .. mode .. ": the hardest is tuned", dampers.high, 1.5)
        t.note(string.format("%s, %s: the mode's own share %s", name, mode, table.concat(dampers.modes, " ")))
      end
      simpleTune_chassisTuner.reset()
      t.sleep(0.5)
      local dampers = t.car(readDampers)
      t.near(name .. ": back to the mode's own damping", dampers.low, 1)
      t.near(name .. ": all of them", dampers.high, 1)
    end
  end},
  {name = "Drive modes: turbo boost", run = function(t)
    local found = 0
    for _, car in ipairs({{"sbr", "TT_AWD_S_DCT"}, {"sbr", "S_AWD_DCT"}, {"vivace", "vivace_S_270_DCT"}, {"vivace", "vivace_rally_pro_asphalt"}}) do
      local name = car[1] .. " " .. car[2]
      if pcall(t.spawn, car[1], car[2]) and t.state().info.hasTurbocharger then
        t.sleep(1)
        local modes = t.car(getModes)
        for _, mode in ipairs(modes) do
          t.tune(nil)
          setMode(t, mode)
          local boost = t.car(readBoost)
          if boost.mode then
            found = found + 1
            t.near(name .. ", " .. mode .. ": stock is the mode's", boost.offset, boost.mode, 0.02)
            t.tune({turboPSI = boost.stock * 0.6})
            t.near(name .. ", " .. mode .. ": the tune adds to it", t.car(readBoost).offset, boost.mode - boost.stock * 0.4, 0.02)
          end
        end
        for _, mode in ipairs(modes) do
          setMode(t, mode)
          local boost = t.car(readBoost)
          if boost.mode then t.near(name .. ", " .. mode .. ": the mode adds to the tune", boost.offset, boost.mode - boost.stock * 0.4, 0.02) end
        end
        t.tune(nil)
        local boost = t.car(readBoost)
        if boost.mode then t.near(name .. ": back to the mode's own boost", boost.offset, boost.mode, 0.02) end
      end
    end
    t.note(found .. " modes that change the boost")
    t.check("there are such modes", found > 0)
  end},
  {name = "Launch control on an engine with a soft rev limiter", run = function(t)
    t.spawn("etk800", "844_250_A")
    local kind = t.car('return powertrain.getDevice("mainEngine").revLimiterType')
    t.note("limiter: " .. tostring(kind))
    t.tune({launch = true, launchRPM = 2000})
    t.car([[local e = powertrain.getDevice("mainEngine") local original = e.setExhaustGainMufflingOffsetRevLimiter rawset(_G, "simpleTuneTestCalls", 0)
      e.setExhaustGainMufflingOffsetRevLimiter = function(...) simpleTuneTestCalls = simpleTuneTestCalls + 1 return original(...) end]])
    for _, mode in ipairs({"off", "comfort"}) do -- without the car's stability control and with it
      t.car(string.format('controller.mainController.setGearboxMode("arcade") controller.getController("driveModes").setDriveMode("%s") simpleTuneTestCalls = 0', mode))
      hold(t, 3)
      local car = t.car([[local e, v = powertrain.getDevice("mainEngine"), electrics.values
        return {state = require("simpleTune/launchControl").getState(), rpm = e.outputAV1 * 9.5493, gear = v.gearIndex, speed = v.wheelspeed, calls = simpleTuneTestCalls}]])
      t.note(mode .. ": " .. jsonEncode(car))
      t.equal(mode .. ": it holds", car.state, "holding")
      t.check(mode .. ": without a flood of sound commands", car.calls < 50, car.calls)
      t.check(mode .. ": below the launch revs", car.rpm < 2300, car.rpm)
      t.car('input.event("throttle", 0, 2)')
      t.sleep(1)
    end
    t.car('input.event("throttle", 0, 2)')
    t.tune(nil)
  end},
  {name = "A supercharger beyond its stock revs", run = function(t)
    for _, car in ipairs({{"moonhawk", "drive"}, {"barstow", "custom"}, {"burnside", "ratrod"}}) do
      t.spawn(car[1], car[2])
      local stock = t.state().result
      local limit = simpleTune_tuner.getRanges().revLimit
      local tuned = t.tune({revLimit = math.min(limit.max, stock.maxRPM + 1500)})
      local curve = tuned.curve
      local before, after
      for i, rpm in ipairs(curve.rpm) do
        if rpm <= stock.maxRPM * 0.98 then before = curve.torque[i] elseif rpm >= stock.maxRPM * 1.03 and not after then after = curve.torque[i] end
      end
      t.note(string.format("%s: %.0f Nm before the stock limit of %.0f RPM, %.0f Nm after it", car[1], before or -1, stock.maxRPM, after or -1))
      t.check(car[1] .. ": the torque does not fall off a cliff", before and after and after > before * 0.8, after)
      t.tune(nil)
    end
  end},
  {name = "The steps of a CVT follow the gearing", run = function(t)
    t.spawn("sunburst2", "base_CVT")
    local readSteps = [[
      local find, controllers = require("simpleTune/upvalues").find, controller.mainController
      local handling = find(find(controllers.sendTorqueData, "controlLogicModule").init, "cvtHandling")
      return shallowcopy(handling.fixedGearRatios)]]
    local before = t.car(readSteps)
    t.check("it has steps", #before > 2, #before)
    t.tune({gearing = 1.25})
    t.sleep(0.2)
    for i, ratio in ipairs(t.car(readSteps)) do t.near("step " .. i, ratio, before[i] / 1.25) end
    t.car("obj:requestReset(RESET_PHYSICS)")
    t.sleep(1)
    for i, ratio in ipairs(t.car(readSteps)) do t.near("step " .. i .. " after a reset", ratio, before[i] / 1.25) end
    t.tune(nil)
    simpleTune_tuner.resetDrivetrain()
    t.sleep(0.5)
    for i, ratio in ipairs(t.car(readSteps)) do t.near("step " .. i .. " at stock", ratio, before[i], 0.0001) end
  end},
  {name = "Hydraulic suspension keeps its own height", run = function(t)
    for _, model in ipairs({"bluebuck", "fullsize"}) do
      t.spawn(model, "lowrider")
      t.sleep(3)
      local stock = robot.readCar(t)
      -- Every beam a hydraulic controller works must not be in the mod's list of springs.
      local shared = t.car([[
        local find, suspension = require("simpleTune/upvalues").find, require("simpleTune/suspension")
        local axles, own, count = find(suspension.apply, "axles"), {}, 0
        for _, axle in pairs(axles) do for _, spring in ipairs(axle.springs) do own[spring.id] = true end end
        for _, hydro in pairs(v.data.hydros or {}) do if own[hydro.beamCID or -1] then count = count + 1 end end
        for _, unit in pairs(v.data.controller or {}) do
          local rows = unit.fileName == "hydraulicSuspension" and v.data[unit.hydraulicBeams or "hydraulicsData"] or {}
          for _, row in pairs(rows) do
            for _, beam in pairs(v.data.beams) do if beam.name and beam.name == row.beamName and own[beam.cid] then count = count + 1 end end
          end
        end
        return count]])
      t.equal(model .. ": no hydraulic beam counts as a spring", shared, 0)
      simpleTune_chassisTuner.change({brakeForce = 1.3, stiffnessFront = 1.4, stiffnessRear = 1.4})
      t.sleep(2.5)
      t.check(model .. ": it stands still", t.car("return obj:getVelocity():length()") < 2)
      simpleTune_chassisTuner.reset()
      t.sleep(2.5)
      robot.compareCars(t, model .. ": back to stock", stock, robot.readCar(t))
    end
  end}
}
