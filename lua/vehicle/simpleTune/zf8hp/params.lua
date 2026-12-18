-- SimpleTune (vehicle side): calibration of the ZF 8HP70 gearbox control.
-- Responsibility: every number the 8HP shift logic uses, with where it comes from.
-- The gear ratios and the torque converter are set on the game side (swap/zf8hp70.lua).
--
-- Sources:
--  [ZF]  ZF 8HP introduction (ZF / Chrysler training): 200 ms shifts, the gears each
--        shift element is applied in, and the list of direct multi-gear shifts.
--  [WIK] Wikipedia "ZF 8HP transmission": 8HP70 ratios and torque rating, "shift times
--        reduced to 0.2 seconds", 8th to 2nd as a direct shift.
--  [HPT] HP Tuners forum, Chrysler ZF8 calibration: converter lock-up by output shaft
--        speed and pedal (20 % pedal: slip at 400, lock at 425 rpm; 50 %: lock at
--        725 rpm), stock nominal slip (shift) time 0.33 s.
--  [BMW] BMW owner's manuals: Sport shifts up later with shorter shift times; in manual
--        mode the gearbox still shifts up at the rev limit and gives no kickdown.
--  [M]   BMW M "M Steptronic" FAQ: converter torque multiplication 1.8, several gears
--        skipped at once on kickdown.
-- Numbers marked "estimate" are not published and were chosen to fit the sources.

local M = {}

-- Direct shifts [ZF]: one shift element opens and one closes. Every other jump of more
-- than one gear is made of these steps. Upshifts use the same pairs the other way.
M.directDown = {[8] = {6, 4, 2}, [7] = {5, 1}, [6] = {4, 3}, [5] = {3, 1}, [4] = {2}, [3] = {1}}

-- Seconds from the shift command until the ratio starts to change (clutch fill). About
-- 0.1 s in stock calibrations [HPT]; the shorter S and M values are estimates.
M.fillTime = {D = 0.1, S = 0.06, M = 0.05}

-- Seconds the ratio change itself takes. D: from light to full pedal. The 0.33 s
-- comfort value is the stock Chrysler target [HPT], 0.2 s the ZF figure [ZF][WIK].
M.upshiftTime = {D = {0.38, 0.26}, S = 0.2, M = 0.18}
M.downshiftTime = {D = 0.33, S = 0.2, M = 0.18}

-- Share of the engine torque taken away while the ratio changes on an upshift. On the
-- real car this is ignition retard, here it is less throttle. Estimate.
M.torqueReduction = {D = 0.3, S = 0.45, M = 0.5}

-- Throttle opened on a coasting downshift in S and M, until the engine matches the
-- new gear. BMW sport programs blip the throttle; the amount is an estimate.
M.blipThrottle = 0.4

-- Shift map, as engine speed in the gear (turbine speed). All estimates within what
-- an 8HP car does: D shifts up early at light pedal, S holds the revs higher [BMW].
M.schedule = {
  D = {upIdle = 2.0, upMinRPM = 1400, downIdle = 1.25, downFullLimit = 0.55, sportyUpLimit = 0.5, sportyShare = 0.3},
  S = {upLimit = 0.5, downLimit = 0.35, downFullLimit = 0.7}
}
M.fullPedal = 0.9       -- from here on, shift at the best point for acceleration
M.kickdownPedal = 0.95  -- "kickdown": jump straight to the lowest usable gear [M]
M.kickdownMargin = 0.85 -- kickdown only picks gears this far below their full-pedal upshift point
M.upshiftMargin = 1.15  -- after an upshift the engine must stay this far above the downshift line
M.downshiftMargin = 0.92 -- after a downshift the engine must stay this far below the upshift line
M.limitShare = 0.97     -- shift up before the limiter cuts in
M.downshiftLimitShare = {auto = 0.9, manual = 0.97} -- highest revs a downshift may give
M.brakeDownshift = 0.15 -- braking raises the downshift line by this share of the limit, per full brake
M.minGearTime = {D = 0.8, S = 0.4, M = 0} -- seconds in a gear before the next automatic shift
M.limitHold = 0.25      -- seconds on the rev limit before an upshift is forced. Estimate.
-- "Fast-off": lifting the pedal quickly holds the gear for a while instead of shifting
-- up, so the engine brakes into the corner [ZF]. Rate in pedal per second; times estimates.
M.fastOffRate = 2.5
M.fastOffHold = {D = 1.5, S = 4}
M.fastOffSporty = 2.5   -- seconds added in D for a driver the game rates as fully aggressive
M.brakeHold = 1         -- seconds without an upshift after the brake is released. Estimate.
M.pedalRisingRate = 1   -- pedal per second; above this the pedal counts as still going down
-- m/s^2 sideways above which the gear is held in a corner [ZF]. Values are estimates.
M.corneringAccel = {D = 6, S = 4}
M.manualMinRPMIdle = 1.1 -- M mode shifts down by itself below this times idle [BMW]

-- Converter lock-up by output shaft speed (rpm) and pedal [HPT]. Above 50 % pedal the
-- line is extended to 900 rpm at full pedal (estimate).
M.lockup = {
  pedalPoints = {{0.2, 425}, {0.5, 725}, {1.0, 900}},
  slipShare = 0.94,      -- slip starts at 400 of 425 rpm [HPT]
  slipAmount = 0.6,      -- lock-up clutch share while slipping. Estimate.
  unlockShare = 0.8,     -- once locked, it opens again below this share of the slip speed
  sportPedal = 0.2,      -- S and M lock up as if the pedal were never above this
  duringShift = {D = 0.8, S = 0.95, M = 0.95}, -- lock-up kept while the ratio changes: the 8HP shifts with the converter closed [ZF]
  openIdle = 1.25,       -- opens below this times idle engine speed
  brakeOpenRPM = 600,    -- opens when braking below this output speed, so the engine can't stall
  rateIn = 4, rateOut = 10 -- per second
}

M.reverseLockup = 0 -- reverse always drives through the converter

return M
