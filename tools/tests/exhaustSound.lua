-- SimpleTune: the straight pipe's sound: every kind of engine gets the right voice, loudness follows
-- the revs, the crackle comes after lifting off, the power changes by a few percent, and the fitted exhaust comes back
-- as it was. About 5 minutes.

local real = "art/sound/blends/%s_exhaust.sfxBlend2D.json"

-- voice: the sound a straight pipe plays, "own" for the car's own sound with the tone of a voice, nil for the
-- general tone. isDiesel: must not crackle.
local cars = {
  {"covet", "DXi_M", "a small four", voice = "i4p_01600cc_motorsport_01"},
  {"bx", "200bx_type_l_M", "a big four", voice = "i4p_02000cc_endurance_01"},
  {"vivace", "vivace_S_350q_M", "a five with a turbo", voice = "i5pt_1983_02000cc_motorsport_01"},
  {"pickup", "d15_4wd_M", "a cross-plane V8", voice = "v8p_cp_2019_05000cc_gt_01"},
  {"sunburst2", "sport_RS_M", "a boxer four", voice = "b4p_2008_02500cc_modified_01"},
  {"autobello", "110_m", "an air-cooled boxer", voice = "own"},
  {"etk800", "856x_340_A", "a straight six", voice = "own"},
  {"bastion", "base_v6_A", "a V6", voice = "own"},
  {"bolide", "350", "a flat-plane V8", voice = "V8_flat"},
  {"scintilla", "gts", "a V10", voice = "own"},
  {"pigeon", "base", "a three", voice = "own"},
  {"nine", "nine_sedan", "an old flathead"},
  {"etk800", "854_150d_M", "a diesel", isDiesel = true}
}

local readSound = [[
  local e = powertrain.getDevice("mainEngine")
  local config, game = e.soundConfiguration.exhaust, require("simpleTune/upvalues").find(e.thermals.reset, "afterFire")
  local params = {}
  for name, value in pairs(config.params) do
    if name:find("^eq_") or name:find("Gain$") or name:find("^base_") or name == "muffled" or name == "main_gain" then params[name] = value end
  end
  return {file = config.blendFile, params = params, quiet = e.soundMinLoadMixExhaust or -1, loud = e.soundMaxLoadMixExhaust or -1,
    instant = e.instantAfterFireCoef, sustained = e.sustainedAfterFireCoef, bang = game.instantAudioSample, shift = game.shiftAudioSample,
    bangVolume = game.instantVolumeCoef, rpm = e.outputRPM, limit = e.maxRPM, idle = e.idleRPM, load = e.instantEngineLoad}]]

-- level: what a voice needs at these revs to be equally loud at all of them. The loudness is the gain without it.
local gainNow = [[
  local e = powertrain.getDevice("mainEngine")
  local gain = e.soundConfiguration.exhaust.params.main_gain
  local isRead, level = pcall(require("simpleTune/upvalues").find(require("simpleTune/exhaustVoiceTone").getGain, "read"), "level")
  return {gain = gain, loudness = gain - (isRead and level or 0), rpm = e.outputRPM, load = e.instantEngineLoad}]]

-- Counts the pops of the crackle and notes the loudest. Only its own function sees the stand-in for the vehicle object.
local watchPops = [==[
  local find, crackle = require("simpleTune/upvalues").find, require("simpleTune/exhaustCrackle")
  local seen, standIn = {count = 0, loudest = 0, times = {}}, setmetatable({}, {__index = function(_, name) return function(_, ...) return obj[name](obj, ...) end end})
  function standIn:playSFXOnceCT(sample, node, volume, ...)
    seen.count, seen.loudest, seen.sample = seen.count + 1, math.max(seen.loudest, volume), sample
    obj:playSFXOnceCT(sample, node, volume, ...)
  end
  setfenv(find(find(crackle.update, "crackle"), "pop"), setmetatable({obj = standIn}, {__index = _G}))
  rawset(_G, "simpleTuneTestPops", seen)]==]

local function press(t, throttle) t.car(string.format('input.event("throttle", %s, 2)', throttle)) end

-- The sound follows a moment after the setting.
local function setExhaust(t, mode)
  t.tune({exhaust = mode})
  t.sleep(1.5)
  t.wait("the exhaust to be " .. mode, function()
    return t.car('return require("simpleTune/upvalues").find(require("simpleTune/exhaustSound").apply, "isStraight")') == (mode == "straight")
  end, 20)
  t.sleep(0.5)
end

local function equalSound(t, what, now, before)
  t.equal(what .. ": the sound", now.file, before.file)
  t.equal(what .. ": its quiet end", now.quiet, before.quiet)
  t.equal(what .. ": its loud end", now.loud, before.loud)
  t.equal(what .. ": the bang", now.bang, before.bang)
  t.equal(what .. ": the shift bang", now.shift, before.shift)
  t.equal(what .. ": the bang's volume", now.bangVolume, before.bangVolume)
  t.equal(what .. ": pops on lifting off", now.instant, before.instant)
  t.equal(what .. ": pops while coasting", now.sustained, before.sustained)
  for name, value in pairs(before.params) do t.near(what .. ": " .. name, now.params[name], value, 0.0001) end
end

local function checkCar(t, car)
  local name = car[3]
  t.spawn(car[1], car[2])
  t.sleep(1)
  local before, stockPower = t.car(readSound), t.state().result.power
  setExhaust(t, "straight")
  local open, gain = t.car(readSound), (t.state().result.power / stockPower - 1) * 100
  local expected = car.voice and car.voice ~= "own" and string.format(real, car.voice) or before.file
  t.equal(name .. ": the sound", open.file, expected)
  local isRecording = car.voice and car.voice:find("cc_") ~= nil
  if car.voice then
    t.equal(name .. ": muffling", open.params.muffled, isRecording and 0.35 or 0)
    t.equal(name .. ": the loud end of the sound", open.loud, 1)
  else
    t.equal(name .. ": the loud end of the sound", open.loud, before.loud)
  end
  -- in neutral, up to the limiter and back
  t.car([[input.event("parkingbrake", 1, 2) controller.mainController.setGearboxMode("realistic") pcall(controller.mainController.shiftToGearIndex, 0)]])
  t.car(watchPops)
  t.sleep(0.5)
  local idle = t.car(gainNow)
  press(t, 1)
  local top = {gain = -100, rpm = 0}
  local clock = hptimer()
  while clock:stop() / 1000 < 2.5 do
    local now = t.car(gainNow)
    if now.rpm > top.rpm then top = now end
  end
  press(t, 0)
  t.sleep(0.6)
  local coasting = t.car(gainNow)
  t.sleep(2.5)
  local pops = t.car("return simpleTuneTestPops")
  local hasBoost = t.car([[local e = powertrain.getDevice("mainEngine") return e.turbocharger.isExisting == true or e.supercharger.isExisting == true]])
  t.check(name .. ": a few percent of power", gain > (car.voice and 0 or -0.5) and gain < (hasBoost and 10.1 or 4.1), gain)
  t.note(string.format("%s: %+.1f %% power%s, idle %.1f dB at %.0f, top %.1f dB at %.0f of %.0f, coasting %.1f dB at %.0f, %d pops up to %.2f %s",
    name, gain, hasBoost and " with boost" or "", idle.gain, idle.rpm, top.gain, top.rpm, open.limit, coasting.gain, coasting.rpm, pops.count, pops.loudest, tostring(pops.sample)))
  t.check(name .. ": reaches high revs", top.rpm > open.limit * 0.7, top.rpm)
  if car.voice then
    t.check(name .. ": within the game's range", top.gain < 9.9 and idle.gain > -29.9, top.gain .. ", " .. idle.gain)
    t.check(name .. ": much louder at high revs than at idle", top.loudness > idle.loudness + 10, top.loudness .. ", " .. idle.loudness)
    t.check(name .. ": quieter with the throttle shut", coasting.loudness < top.loudness - 5, coasting.loudness .. ", " .. top.loudness)
  end
  t.equal(name .. ": crackles", pops.count > 0, not car.isDiesel)
  -- a reset gives the car new pipe ends and starts the game's sound anew
  t.car('obj:requestReset(RESET_PHYSICS) return 1')
  t.sleep(1.5)
  local reset = t.car(readSound)
  t.equal(name .. ", reset: the sound", reset.file, open.file)
  t.near(name .. ", reset: muffling", reset.params.muffled, open.params.muffled, 0.001)
  setExhaust(t, "stock")
  equalSound(t, name .. ", back to the fitted exhaust", t.car(readSound), before)
end

local tests = {}
for _, car in ipairs(cars) do table.insert(tests, {name = "Exhaust sound: " .. car[3], run = function(t) checkCar(t, car) end}) end

table.insert(tests, {name = "Exhaust sound: a swapped engine and a reloaded car", run = function(t)
  t.spawn("covet", "DXi_M")
  setExhaust(t, "straight")
  t.loadCatalog()
  local vehicleId, engine = t.state().vehicleId, nil
  for _, other in ipairs(simpleTune_catalog.getEngines()) do
    if other.folder == "scintilla" and other.part == "scintilla_engine_5.0_v10" then engine = other end
  end
  if not t.check("the V10 to swap in", engine) then return end
  t.rebuild("the swap", function() simpleTune_swapper.swap(vehicleId, engine) end)
  t.sleep(1)
  local swapped = t.car(readSound)
  t.check("the V10's own sound", swapped.file:find("V10") ~= nil, swapped.file)
  t.equal("wide open", swapped.params.muffled, 0)
  t.equal("with the whole of the sound", swapped.loud, 1)
  t.rebuild("the own engine", function() simpleTune_swapper.restore(vehicleId) end)
  t.sleep(1)
  t.equal("the small four's voice again", t.car(readSound).file, string.format(real, cars[1].voice))
  t.rebuild("Ctrl+R", function() core_vehicle_manager.reloadVehicle(0) end)
  t.sleep(1)
  t.equal("and after a reload", t.car(readSound).file, string.format(real, cars[1].voice))
  t.tune(nil)
end})

-- A shift or the rev limiter shuts the engine off for a moment, and the driver has not lifted off.
table.insert(tests, {name = "Exhaust sound: no crackle while the pedal is down", run = function(t)
  t.spawn("covet", "DXi_M")
  setExhaust(t, "straight")
  t.car([[input.event("parkingbrake", 1, 2) controller.mainController.setGearboxMode("realistic") pcall(controller.mainController.shiftToGearIndex, 0)]])
  t.car(watchPops)
  press(t, 1)
  t.sleep(4)
  t.equal("pops of the crackle on the rev limiter", t.car("return simpleTuneTestPops.count"), 0)
  press(t, 0)
  t.sleep(3)
  t.check("pops after it", t.car("return simpleTuneTestPops.count") > 0)
  t.tune(nil)
end})

-- Moving the rev limit moves neither the sound nor the torque at the same revs. At a steady idle the tone is not sent again.
table.insert(tests, {name = "Exhaust sound: the rev limit slider leaves it alone", run = function(t)
  local readPipe = [[
    local pipe, flow, e = require("simpleTune/exhaustPipe"), require("simpleTune/exhaustFlow"), powertrain.getDevice("mainEngine")
    return {share = pipe.getLimitShare() / e.outputRPM * 10000, middle = flow.getChange(3300, 150), high = flow.getChange(5500, 150), limit = e.maxRPM}]]
  t.spawn("covet", "DXi_M")
  setExhaust(t, "straight")
  local before = t.car(readPipe)
  t.tune({exhaust = "straight", revLimit = 11000})
  t.sleep(1)
  local after = t.car(readPipe)
  t.equal("the new rev limit", after.limit, 11000)
  t.near("the revs for the sound", after.share, before.share, 0.001)
  t.near("the torque in the dip", after.middle, before.middle, 0.001)
  t.near("the torque at high revs", after.high, before.high, 0.001)
  t.check("which it does change", before.middle < 0 and before.high > 0, before.middle .. ", " .. before.high)
  t.car([[
    local e = powertrain.getDevice("mainEngine")
    local send, count = e.setEngineSoundParameter, 0
    rawset(_G, "simpleTuneTestSends", function() e.setEngineSoundParameter = send return count end)
    e.setEngineSoundParameter = function(device, id, name, ...)
      if name:find("LoadGain$") then count = count + 1 end
      return send(device, id, name, ...)
    end]])
  t.sleep(1)
  t.equal("load gains sent again", t.car("return simpleTuneTestSends()"), 0)
  t.tune(nil)
end})

-- An error while the car runs switches the straight pipe off for this car, and it sounds as it came.
table.insert(tests, {name = "Exhaust sound: the fitted exhaust comes back after an error", run = function(t)
  t.expectLog("exhaustSound is switched off")
  t.spawn("covet", "DXi_M")
  local before = t.car(readSound)
  setExhaust(t, "straight")
  t.car([[require("simpleTune/exhaustVoiceTone").getTone = function() error("made up by a test") end]])
  t.sleep(1)
  equalSound(t, "after the error", t.car(readSound), before)
  t.check("and the car lives", t.car('return powertrain.getDevice("mainEngine").outputRPM') > 300)
end})

return tests
