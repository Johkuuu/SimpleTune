-- SimpleTune: makes the car shift the way its new gearbox needs, at revs that suit its own
-- engine. How it shifts (modes, times) comes from the gearbox, at which revs from the car.
-- The shift points at full throttle are worked out by the game itself when the car starts,
-- or are the ones the engine asks for, as truck engines do.

local M = {}

local idleMargin = 1.15 -- never shift down or launch closer to idle than this
-- Shares of the redline. An easy-going car shifts up at 42 % of it.
local usualShiftUp, lowestShiftUp, highestShiftUp = 0.42, 0.28, 0.62
local cvtHighest = 0.93 -- at full throttle a CVT holds the engine here
local launchStart, launchTarget = 0.31, 0.46
local smallestFactor, biggestFactor = 0.3, 3
local shiftDownReserve = 0.9 -- of the revs after a shift up at full throttle: no shift back down above it

-- Everything in the car's vehicleController section that belongs to the gearbox. The rest,
-- for example the speed limit, stays the car's.
local gearboxKeys = {
  "lowShiftDownRPM", "lowShiftUpRPM", "highShiftDownRPM", "highShiftUpRPM", "calculateOptimalLoadShiftPoints", "shiftDownRPMOffsetCoef",
  "automaticModes", "defaultAutomaticMode", "defaultAutomaticForwardMode", "defaultForwardMode", "hShifterModePositions", "shiftLogicName",
  "wheelSlipUpThreshold", "wheelSlipDownThreshold", "shiftPreventionSlipEnabled", "shiftPreventionJumpEnabled",
  "transmissionGearChangeDelay", "transmissionShiftDelay", "neutralSelectionDelay",
  "minGearChangeTime", "maxGearChangeTime", "sportGearChangeTime", "throttleCoefWhileShifting", "ignitionCutTime",
  "gearboxDecisionSmoothingUp", "gearboxDecisionSmoothingDown", "useSmartAggressionCalculation",
  "aggressionSmoothingUp", "aggressionSmoothingDown", "aggressionHoldOffThrottleDelay",
  "autoDownShiftInM", "autoDownShiftInMMinGear", "clutchInRate", "clutchOutRate", "dctClutchTime",
  "cvtHighRPM", "cvtLowRPM", "cvtAggression", "cvtTargetRPMMap", "cvtSportGearRatios", "cvtSportGearShiftCooldown", "cvtLockupSmoothing",
  "cvtGearRatioSmoothingIn", "cvtGearRatioSmoothingOut", "cvtTargetAVSmoothingIn", "cvtTargetAVSmoothingOut"
}
-- These belong to the torque converter, so they go or stay together with it.
local lockupKeys = {
  "torqueConverterLockupRPM", "torqueConverterLockupMinGear", "torqueConverterLockupRange", "torqueConverterLockupRate",
  "torqueConverterLockupInRate", "torqueConverterLockupOutRate", "torqueConverterLockupRatioWhileShifting",
  "torqueConverterHasPartialLockup", "torqueConverterMinPartialLockupRatio", "partialLockupTipInThreshold", "partialLockupTipInGain",
  "lockupMinWheelspeed", "lockupMinRpmDiff", "lockupMaxRpmDiff"
}

local function isRPM(value)
  return type(value) == "number" and value > 0 and value < math.huge -- 0 means "never shift"
end

-- The average over the gears, nil if there is none.
local function getAverage(value)
  if isRPM(value) then return value end
  local sum, count = 0, 0
  for _, rpm in pairs(type(value) == "table" and value or {}) do
    if isRPM(rpm) then sum, count = sum + rpm, count + 1 end
  end
  return count > 0 and sum / count or nil
end

local function clamp(value, lowest, highest) return math.min(math.max(value, lowest), highest) end

-- Works on a number and on a list with one number per gear.
local function scale(section, key, factor, minRPM)
  local value = section[key]
  if type(value) == "table" then
    for gear, rpm in pairs(value) do
      if isRPM(rpm) then value[gear] = math.max(rpm * factor, minRPM) end
    end
  elseif isRPM(value) then
    section[key] = math.max(value * factor, minRPM)
  end
end

-- A key the donor doesn't have goes as well: the car's own value came with its own gearbox, and what a
-- gearbox leaves out it leaves to the game. A value of the old one can keep the new one in first gear.
local function replace(controller, donor, keys)
  for _, key in ipairs(keys) do controller[key] = deepcopy(donor[key]) end
end

-- The forward ratios, the lowest gear first.
local function getForwardRatios(gearbox)
  local ratios = {}
  for _, ratio in ipairs(gearbox.gearRatios or {}) do
    if ratio > 0 then table.insert(ratios, ratio) end
  end
  return ratios
end

-- What the engine asks for at full throttle: {up, down}, nil if that is left to the game.
local function getOwnHighShift(controller)
  local up = not controller.calculateOptimalLoadShiftPoints and getAverage(controller.highShiftUpRPM)
  return up and {up = up, down = getAverage(controller.highShiftDownRPM)} or nil
end

local function matchFullThrottle(controller, ownHighShift, ratios, minRPM)
  controller.calculateOptimalLoadShiftPoints = ownHighShift == nil
  controller.highShiftUpRPM, controller.highShiftDownRPM = nil, nil
  if not ownHighShift then return end
  local biggestStep = 1
  for gear = 2, #ratios do biggestStep = math.min(biggestStep, ratios[gear] / ratios[gear - 1]) end
  local highest = ownHighShift.up * biggestStep * shiftDownReserve
  controller.highShiftUpRPM = ownHighShift.up
  controller.highShiftDownRPM = math.max(math.min(ownHighShift.down or highest, highest), minRPM)
end

local function matchGears(controller, ownShiftUp, redline, minRPM)
  local wanted = clamp(ownShiftUp or usualShiftUp * redline, lowestShiftUp * redline, highestShiftUp * redline)
  local average = getAverage(controller.lowShiftUpRPM)
  local factor = average and clamp(wanted / average, smallestFactor, biggestFactor) or 1
  if not average then controller.lowShiftUpRPM = wanted end
  if not getAverage(controller.lowShiftDownRPM) then controller.lowShiftDownRPM = wanted * 0.5 end
  scale(controller, "lowShiftUpRPM", factor, minRPM)
  scale(controller, "lowShiftDownRPM", factor, minRPM)
  return factor
end

-- cvtTargetRPMMap: a header row, then one row per throttle position with the revs from
-- the second value on. Calls func(row, column) for each of the revs.
local function forEachTarget(controller, func)
  local map = type(controller.cvtTargetRPMMap) == "table" and controller.cvtTargetRPMMap or {}
  for i = 2, #map do
    for column = 2, type(map[i]) == "table" and #map[i] or 0 do
      if isRPM(map[i][column]) then func(map[i], column) end
    end
  end
end

-- Does nothing for a car without such a map.
function M.scaleMap(controller, factor, minRPM)
  forEachTarget(controller, function(row, column) scale(row, column, factor, minRPM) end)
end

local function matchStepless(controller, redline, minRPM)
  local highest = getAverage(controller.cvtHighRPM)
  forEachTarget(controller, function(row, column) highest = math.max(highest or 0, row[column]) end)
  local factor = highest and clamp(cvtHighest * redline / highest, smallestFactor, biggestFactor) or 1
  scale(controller, "cvtHighRPM", factor, minRPM)
  scale(controller, "cvtLowRPM", factor, minRPM)
  -- Also with a map: only one of the game's two kinds of CVT code reads it, the other needs these.
  controller.cvtHighRPM = controller.cvtHighRPM or cvtHighest * redline
  controller.cvtLowRPM = controller.cvtLowRPM or minRPM
  M.scaleMap(controller, factor, minRPM)
  return factor
end

-- A centrifugal clutch closes by itself as the revs rise.
local function matchEngaging(vehicle, donor, factor, minRPM)
  if not donor.coupling or donor.coupling.type ~= "centrifugalClutch" then return end
  scale(vehicle.clutch, "engageRPMStart", factor, minRPM)
  scale(vehicle.clutch, "engageRPMEnd", factor, minRPM * 1.3)
end

-- The game's own values for a car that says nothing are too high for a diesel.
local function fillLaunch(controller, redline, minRPM)
  controller.clutchLaunchStartRPM = controller.clutchLaunchStartRPM or math.max(launchStart * redline, minRPM)
  controller.clutchLaunchTargetRPM = controller.clutchLaunchTargetRPM or math.max(launchTarget * redline, minRPM)
end

-- For a gearbox of the same type that says nothing at all about shifting. None of the game's is like
-- that. The car then goes on shifting its own way, only the revs of single gears don't fit any more.
local function keepOwnWay(controller)
  controller.lowShiftDownRPM, controller.lowShiftUpRPM = getAverage(controller.lowShiftDownRPM), getAverage(controller.lowShiftUpRPM)
end

-- donor: see gearboxDonor.lua. stats: see engineStats.lua. ownType: type of the car's own gearbox.
function M.apply(vehicle, donor, stats, keepsCoupling, ownType)
  vehicle.vehicleController = vehicle.vehicleController or {}
  local controller, donorController = vehicle.vehicleController, donor.sections.vehicleController
  local ownShiftUp, ownHighShift = getAverage(controller.lowShiftUpRPM), getOwnHighShift(controller)
  if next(donorController) == nil and ownType == donor.gearbox.type then
    keepOwnWay(controller)
  else
    replace(controller, donorController, gearboxKeys)
  end
  if not keepsCoupling then replace(controller, donorController, lockupKeys) end

  local ratios = getForwardRatios(vehicle.gearbox)
  local minGear = tonumber(controller.torqueConverterLockupMinGear)
  if #ratios > 0 and minGear then controller.torqueConverterLockupMinGear = math.min(minGear, #ratios) end

  local redline = stats.redline
  if not redline or redline <= 0 then return end
  local minRPM = (tonumber(vehicle.mainEngine.idleRPM) or 0) * idleMargin
  local factor
  if donor.gearbox.type == "cvtGearbox" then
    factor = matchStepless(controller, redline, minRPM)
  else
    factor = matchGears(controller, ownShiftUp, redline, minRPM)
    matchFullThrottle(controller, ownHighShift, ratios, minRPM)
  end
  if not keepsCoupling then
    scale(controller, "torqueConverterLockupRPM", factor, minRPM)
    matchEngaging(vehicle, donor, factor, minRPM)
  end
  fillLaunch(controller, redline, minRPM)
end

return M
