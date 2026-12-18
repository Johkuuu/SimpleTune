-- SimpleTune (vehicle side): gearbox control of the ZF 8HP70 swap gearbox.
-- Responsibility: the interface the game's vehicleController expects from a shift logic
-- (chosen with "shiftLogicName" in the car's data, see swap/gearboxGraft.lua on the game
-- side). The work is done by the modules in lua/vehicle/simpleTune/zf8hp/.

local M = {}

local abs, max = math.abs, math.max
local avToRPM = 30 / math.pi

local params = require("simpleTune/zf8hp/params")
local selector = require("simpleTune/zf8hp/selector")
local schedule = require("simpleTune/zf8hp/schedule")
local shiftControl = require("simpleTune/zf8hp/shiftControl")
local lockup = require("simpleTune/zf8hp/lockup")
local arcade = require("simpleTune/zf8hp/arcade")

local engine, gearbox, sharedFunctions
local behavior = "realistic"
local forwardPosition = "D"
local manualGear       -- the gear chosen in M
local timeInGear, lastGear = 0, 0
local limitTime, liftHold, lastThrottle, pedalRising = 0, 0, 0, false -- see schedule.pickAutomatic
local pedalSmoother    -- the pedal the shift map works from: follows quickly, lets go slowly
local context = {}     -- reused every frame, see schedule.pickAutomatic

M.currentGearIndex, M.throttle, M.brake, M.clutchRatio = 0, 0, 0, 1
M.isArcadeSwitched, M.isSportModeActive, M.isManualModeActive = false, false, false
M.smoothedAvgAVInput, M.rpm, M.idleRPM, M.maxRPM = 0, 0, 0, 0
M.engineThrottle, M.engineLoad, M.engineTorque, M.flywheelTorque, M.gearboxTorque = 0, 0, 0, 0, 0
M.ignition, M.isEngineRunning, M.oilTemp, M.waterTemp, M.checkEngine = true, 0, 0, 0, false
M.shiftingAggression, M.energyStorages = 0, {}

local function outputAV() return gearbox.outputAV1 or 0 end

-- Puts the gearbox in the state of the selector position.
local function applyPosition()
  local letter = selector.letter()
  M.isSportModeActive, M.isManualModeActive = letter == "S", letter == "M"
  if letter == "P" or letter == "N" then
    shiftControl.engage(0)
    gearbox:setMode(letter == "P" and "park" or "neutral")
    return
  end
  gearbox:setMode("drive")
  if letter == "R" then
    if gearbox.gearIndex > -1 then shiftControl.engage(-1) end
  elseif gearbox.gearIndex < 1 then
    -- Rolling backwards, a forward position starts in first like the real gearbox.
    local gear = outputAV() < 0 and 1 or schedule.lowestUsable(outputAV(), engine.maxAV * 0.9)
    shiftControl.engage(manualGear or gear)
  end
end

local function setPosition(position)
  if position:sub(1, 1) == "M" then manualGear = tonumber(position:sub(2)) else manualGear = nil end
  selector.set(position)
  applyPosition()
end

local function moveLever(direction)
  local from, to = selector.get(), selector.neighbour(direction)
  local safety = M.gearboxHandling and M.gearboxHandling.gearboxSafety
  if from:sub(1, 1) == "M" then
    local gear = tonumber(to:sub(2))
    if not gear then
      -- Out of M1 past the bottom only when nearly stopped, like the game's own automatics.
      if safety and (electrics.values.wheelspeed or 0) > 2 then return end
    elseif direction < 0 and schedule.wouldOverRev(gear, outputAV()) then
      return -- the real gearbox refuses a downshift that would over-rev the engine
    end
  elseif to == "M1" then
    to = "M" .. max(gearbox.gearIndex, 1) -- M starts in the gear the car is in
  end
  setPosition(to)
end

local function shiftToGearIndex(index)
  local positions = {[-1] = "R", [0] = "N", [1] = "P", [2] = "D", [3] = "S", [4] = "M1"}
  local position = positions[index] or "N"
  if position == "M1" then position = "M" .. max(gearbox.gearIndex, 1) end
  setPosition(position)
end

local function updateExposedData()
  M.rpm = engine.outputAV1 * avToRPM
  M.smoothedAvgAVInput = sharedFunctions.updateAvgAVSingleDevice("gearbox")
  local thermals = engine.thermals
  M.waterTemp = thermals and (thermals.coolantTemperature or thermals.oilTemperature) or 0
  M.oilTemp = thermals and thermals.oilTemperature or 0
  M.checkEngine = engine.isDisabled or false
  M.ignition = electrics.values.ignitionLevel > 1
  M.engineThrottle = engine.isDisabled and 0 or M.throttle
  M.engineLoad = engine.isDisabled and 0 or engine.instantEngineLoad
  M.running = not engine.isDisabled
  M.engineTorque, M.flywheelTorque, M.gearboxTorque = engine.combustionTorque or 0, engine.outputTorque1 or 0, gearbox.outputTorque1 or 0
  local starting = engine.starterMaxAV and engine.starterEngagedCoef
  M.isEngineRunning = starting and ((engine.outputAV1 > engine.starterMaxAV * 0.8 and engine.starterEngagedCoef <= 0) and 1 or 0) or 1
  M.isShifting = gearbox.isShifting or shiftControl.isBusy()
  M.minGearIndex, M.maxGearIndex = abs(gearbox.minGearIndex), gearbox.maxGearIndex
  M.shiftingAggression = M.smoothedValues.drivingAggression
end

local function chooseGear(letter, pedal, throttle, brake)
  local c = context
  c.mode = letter == "S" and "S" or "D"
  c.gear, c.pedal, c.rawPedal, c.brake = gearbox.gearIndex, pedal, throttle, brake
  c.aggression, c.outAV, c.timeInGear = M.smoothedValues.drivingAggression or 0, outputAV(), timeInGear
  c.slipUp, c.slipDown = M.shiftPreventionData.wheelSlipShiftUp, M.shiftPreventionData.wheelSlipShiftDown
  c.sideAccel = sensors and sensors.gx2 or 0
  c.limitTime, c.liftHold, c.pedalRising = limitTime, liftHold, pedalRising
  if letter == "M" then
    local gear = schedule.pickManual(c, manualGear or c.gear)
    if gear ~= manualGear then
      manualGear = gear
      selector.set("M" .. gear)
    end
    return gear
  end
  local gear, upAV, downAV = schedule.pickAutomatic(c)
  M.shiftBehavior.shiftUpAV, M.shiftBehavior.shiftDownAV = upAV, downAV -- for the game's shift point display
  return gear
end

local function update(dt)
  local throttle, brake = M.inputValues.throttle, M.inputValues.brake
  M.isArcadeSwitched = false
  if behavior == "arcade" then
    throttle, brake, M.isArcadeSwitched = arcade.swapInputs(throttle, brake, gearbox.gearIndex, M.smoothedValues.avgAV)
    local wanted
    wanted, brake = arcade.choosePosition(M, selector.get(), gearbox.gearIndex, throttle, brake, forwardPosition, true)
    if wanted then setPosition(wanted) end
  end

  local letter = selector.letter()
  local mode = (letter == "S" or letter == "M") and letter or "D"
  local pedal = pedalSmoother:get(throttle, dt)
  schedule.update(dt)
  local shiftingTo = shiftControl.update(dt)
  if gearbox.gearIndex ~= lastGear then timeInGear, lastGear = 0, gearbox.gearIndex else timeInGear = timeInGear + dt end
  limitTime = schedule.atLimit(engine.outputAV1) and limitTime + dt or 0
  local pedalRate = dt > 0 and (throttle - lastThrottle) / dt or 0
  pedalRising = pedalRate > params.pedalRisingRate
  if -pedalRate > params.fastOffRate and lastThrottle > 0.3 then
    liftHold = params.fastOffHold[mode] or params.fastOffHold.D
    if mode == "D" then liftHold = liftHold + params.fastOffSporty * (M.smoothedValues.drivingAggression or 0) end
  elseif throttle > lastThrottle + 0.01 then
    liftHold = 0 -- back on the pedal
  else
    liftHold = max(liftHold - dt, brake > 0.05 and params.brakeHold or 0)
  end
  lastThrottle = throttle

  if selector.isForward() and gearbox.gearIndex >= 1 and not shiftingTo then
    local target = chooseGear(letter, pedal, throttle, brake)
    if target ~= gearbox.gearIndex then shiftControl.request(target, mode, pedal) end
  end

  lockup.update(dt, mode, pedal, brake, shiftControl.isBusy())
  throttle = shiftControl.adjustThrottle(throttle)
  if behavior == "arcade" and letter == "N" then throttle = 0 end
  M.throttle, M.brake = throttle, brake
  M.currentGearIndex = shiftingTo or gearbox.gearIndex
  updateExposedData()
end

local function gearboxBehaviorChanged(newBehavior)
  behavior = newBehavior == "arcade" and "arcade" or "realistic"
  if behavior == "arcade" then
    M.shiftUp, M.shiftDown = sharedFunctions.warnCannotShiftSequential, sharedFunctions.warnCannotShiftSequential
    M.shiftToGearIndex = sharedFunctions.switchToRealisticBehavior
    local gear = gearbox.gearIndex
    setPosition(gear > 0 and forwardPosition or gear < 0 and "R" or "N")
  else
    M.shiftUp = function() moveLever(1) end
    M.shiftDown = function() moveLever(-1) end
    M.shiftToGearIndex = shiftToGearIndex
    applyPosition()
  end
end

local function init(jbeamData, sharedFunctionTable)
  sharedFunctions = sharedFunctionTable
  engine, gearbox = powertrain.getDevice("mainEngine"), powertrain.getDevice("gearbox")
  selector.init(gearbox.maxGearIndex, jbeamData.defaultAutomaticMode or "P")
  schedule.init(engine, gearbox, params)
  shiftControl.init(engine, gearbox, params)
  lockup.init(engine, gearbox, params)
  pedalSmoother = newTemporalSmoothing(1.5, 8) -- the game's smoother: rate towards zero, rate away from it
  forwardPosition, manualGear, timeInGear, lastGear = "D", nil, 0, 0
  limitTime, liftHold, lastThrottle = 0, 0, 0
  M.currentGearIndex, M.throttle, M.brake = 0, 0, 0
  M.maxRPM, M.idleRPM = engine.maxRPM, engine.idleRPM
  M.maxGearIndex, M.minGearIndex = gearbox.maxGearIndex, abs(gearbox.minGearIndex)
  M.energyStorages = sharedFunctions.getEnergyStorages({engine})
  applyPosition()
end

local function getGearName() return selector.gearName(gearbox.gearIndex) end

local function setDefaultForwardMode(position)
  forwardPosition = (position == "S") and "S" or "D"
  if selector.letter() == "D" or selector.letter() == "S" then setPosition(forwardPosition) end
end

M.init = init
M.gearboxBehaviorChanged = gearboxBehaviorChanged
M.updateGearboxGFX = update
M.shiftUp = function() moveLever(1) end
M.shiftDown = function() moveLever(-1) end
M.shiftToGearIndex = shiftToGearIndex
M.getGearName = getGearName
M.getGearPosition = selector.position
M.setDefaultForwardMode = setDefaultForwardMode
M.sendTorqueData = function() engine:sendTorqueData() end
M.areShiftLEDsInUse = function() return behavior ~= "arcade" and M.isManualModeActive end
M.getState = function() return {grb_mde = selector.get()} end
M.setState = function(data)
  if type(data) == "table" and type(data.grb_mde) == "string" and selector.exists(data.grb_mde) then setPosition(data.grb_mde) end
end

-- For SimpleTune's live data: lock-up share (0..1) and the position name.
M.getLockup = lockup.get

return M
