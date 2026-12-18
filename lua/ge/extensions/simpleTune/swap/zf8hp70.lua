-- SimpleTune: data of the ZF 8HP70 eight-speed automatic, the swap gearbox.
-- Responsibility: the hardware: ratios, torque converter and gearbox device values.
-- How it shifts is decided on the vehicle side (lua/vehicle/simpleTune/zf8hp/).
--
-- Why the 8HP70: the first generation 8HP70 (2009-) is the 8HP most used in engine
-- swaps. It sits behind the BMW V8s and the Chrysler 5.7 HEMI (Charger, Challenger,
-- Ram 1500), so it is common and cheap, and swap shops recommend it over the costly
-- 8HP90 (Street Machine, "Tech: Eight-speed ZF 8HP transmission").
-- Ratios and rating: Wikipedia "ZF 8HP transmission" (8HP70, 1st generation).

local M = {}

M.id = "zf8hp70"
M.name = "ZF 8HP70 8-speed automatic"
M.ratedTorque = 700 -- Nm, ZF's rating for the 8HP70

-- Reverse, neutral, 1st to 8th.
M.gearRatios = {-3.317, 0, 4.714, 3.143, 2.106, 1.667, 1.285, 1.000, 0.839, 0.667}

-- The game's automatic gearbox device. The ratio change time is set per shift by the
-- shift logic, so its own minimum is kept short.
M.gearbox = {
  gearChangeTime = 0.05,
  shiftEfficiency = 0.7,  -- torque passed on while the ratio changes; clutch-to-clutch shifts keep most of it
  friction = 1.2,
  dynamicFriction = 0.0003,
  torqueLossCoef = 0.02,  -- about 98 % efficient in gear
  parkLockTorque = 2000,
  oneWayViscousCoef = 5,
  gearWhineCoefsInput = {0, 0, 0, 0, 0, 0, 0, 0, 0, 0}, -- a quiet planetary gearbox
  gearWhineCoefsOutput = {0, 0, 0, 0, 0, 0, 0, 0, 0, 0}
}

-- Torque converter. 1.8 is the torque multiplication BMW M gives for its 8HP converter.
-- The game's converter has no published 8HP equivalent for its size, so the diameter
-- is set to stall at about 2,300 rpm behind a 530 Nm engine like the 5.7 HEMI
-- (estimate; ZF does not publish a stall speed). Stronger engines stall higher.
M.torqueConverter = {
  converterDiameter = 0.31,
  converterStiffness = 10,
  couplingAVRatio = 0.85,
  stallTorqueRatio = 1.8,
  lockupClutchDampRatio = 0.15
}
M.lockupMargin = 1.3 -- the lock-up clutch holds this times the engine's peak torque

-- Values for the game's vehicleController. The shift logic itself is
-- lua/vehicle/controller/vehicleController/shiftLogic/simpleTuneZF8HP.lua.
M.controller = {
  shiftLogicName = "simpleTuneZF8HP",
  defaultAutomaticMode = "P",
  automaticModes = "PRNDSM",
  calculateOptimalLoadShiftPoints = false
}

return M
