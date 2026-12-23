-- SimpleTune: the Dyno page and the curves behind it.

local function getCurves(t)
  local state = t.state()
  return simpleTune_dyno.getNow(state), simpleTune_dyno.getUntuned(state), simpleTune_dyno.getOriginal(state)
end

-- The peaks of a curve are those the rest of the window shows.
local function checkPeaks(t, what, curve, figures)
  if not t.check(what .. ": a curve", curve) then return end
  t.near(what .. ": peak power", curve.peakPower, figures.power, 0.005)
  t.near(what .. ": peak torque", curve.peakTorque, figures.torque, 0.005)
  t.check(what .. ": enough points", curve.count > 20 and curve.count < 130, curve.count)
end

local function checkNow(t, what)
  checkPeaks(t, what, getCurves(t), t.state().result)
end

-- Drives, and compares the points of the run with the curve. lowest, highest: shares of the
-- curve's peak power the run has to reach.
local function checkRun(t, what, seconds, lowest, highest)
  t.drive(seconds)
  local run, now = simpleTune_dyno.getRun(t.state()), getCurves(t)
  if not t.check(what .. ": a run", run) then return end
  local count = 0
  for _ in pairs(run.torque) do count = count + 1 end
  local share = run.peakPower / now.peakPower
  t.note(string.format("%s: %d points, %.1f %% of the curve's power, %.1f %% of its torque", what, count, share * 100, run.peakTorque / now.peakTorque * 100))
  t.check(what .. ": enough points", count > 15, count)
  t.check(what .. ": reaches the curve", share >= lowest and share <= highest, share)
end

return {
  {name = "Dyno: the curves follow the sliders", run = function(t)
    t.spawn("covet", "turbo")
    simpleTune_dyno.onDeserialized({}) -- nothing kept from an earlier run
    t.rebuild("the same car again", function() core_vehicles.replaceVehicle("covet", {config = "vehicles/covet/turbo.pc"}) end)
    t.tab("dyno")
    local now, untuned, original = getCurves(t)
    checkNow(t, "stock")
    checkRun(t, "turbo", 8, 0.97, 1.03)
    t.shot("dyno run with a turbo")
    t.check("the car as it came is known", original)
    t.near("stock equals untuned", now.peakPower, untuned.peakPower, 0.005)
    t.tune({power = 1.5})
    t.check("a change clears the run", not simpleTune_dyno.getRun(t.state()))
    checkNow(t, "power at 150 %")
    now, untuned = getCurves(t)
    t.near("150 % against no tune", now.peakPower, untuned.peakPower * 1.5, 0.01)
    t.frames(2)
    t.click("Keep curve")
    t.near("the kept curve", simpleTune_dyno.getKept().peakPower, now.peakPower, 0.001)
    t.tune({power = 2})
    t.click("##simpleTuneDynoChart", 0.6)
    t.shot("dyno kept curve")
  end},
  {name = "Dyno: before and after an engine swap", run = function(t)
    local vehicleId = t.state().vehicleId
    local _, _, original = getCurves(t)
    t.tune(nil)
    local engine = t.pickEngine()
    if not t.check("an engine to swap in", engine) then return end
    t.tab("dyno")
    t.rebuild("the swap", function() simpleTune_swapper.swap(vehicleId, engine) end)
    local now, _, after = getCurves(t)
    checkNow(t, "swapped")
    t.check("still the same car as it came", after == original)
    t.check("a stronger curve", now.peakPower > original.peakPower)
    checkRun(t, "engine without boost", 6, 0.99, 1.005)
    t.click("##simpleTuneSegmentAs it came")
    t.click("##simpleTuneDynoChart", 0.5)
    t.shot("dyno swap")
    t.rebuild("the own engine", function() simpleTune_swapper.restore(vehicleId) end)
    t.near("the own curve again", getCurves(t).peakPower, original.peakPower, 0.01)
    t.releaseMouse()
    t.shot("dyno restored")
  end},
  {name = "Dyno: electric motors, another car and no engine", run = function(t)
    t.spawn("vivace", "vivace_E")
    t.tab("dyno")
    local _, _, original = getCurves(t)
    checkNow(t, "electric")
    t.check("the kept curve is still there", simpleTune_dyno.getKept())
    t.check("the car as it came is this one", original and original.name == t.state().info.displayName, original and original.name)
    checkRun(t, "electric", 6, 0.95, 1.02)
    t.click("##simpleTuneDynoChart", 0.3)
    t.shot("dyno electric")
    t.spawn("tsfb", "unloaded")
    t.tab("dyno")
    t.check("no curve for a trailer", not getCurves(t))
    t.shot("dyno trailer")
  end},
  {name = "Dyno: nitrous is left out, boost of a kit is not", run = function(t)
    t.spawn("bastion", "street_tuned")
    t.check("it has nitrous", (t.state().result.nitrousPower or 0) > 1, t.state().result.nitrousPower)
    checkNow(t, "nitrous car")
    t.loadCatalog()
    local kit
    for _, row in ipairs(simpleTune_boostKits.addTo({})) do
      if row.kind == "turbocharger" then kit = row end
    end
    t.rebuild("the turbo kit", function() simpleTune_boostKits.pick(kit, kit.options[#kit.options]) end)
    t.tab("dyno")
    local now, _, original = getCurves(t)
    checkNow(t, "with the kit")
    t.check("the kit adds power", original and now.peakPower > original.peakPower * 1.05)
    t.shot("dyno turbo kit")
  end},
  {name = "A gauge pinned a second time stands before the window", run = function(t)
    t.spawn("covet", "turbo")
    t.tab("liveData")
    local pins = simpleTune_ui_pinnedGauges
    local key = "power"
    if pins.isPinned(key) then pins.toggle(key) end
    pins.toggle(key)
    t.sleep(0.3)
    pins.toggle(key)
    t.sleep(0.3)
    pins.toggle(key)
    t.sleep(0.3)
    t.shot("gauge pinned again")
    pins.toggle(key)
  end}
}
