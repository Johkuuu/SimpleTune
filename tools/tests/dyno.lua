-- SimpleTune: the Dyno page and the curves behind it.

local dynoAxes = require("simpleTune/ui/dynoAxes")
local dynoCurves = require("simpleTune/dynoCurves")

-- What the page shows: the curve of now, the faint one or nil, and whether that is the car as it came.
local function getCurves(t)
  return simpleTune_dyno.getNow(t.state()), simpleTune_dyno.getBefore(t.state())
end

-- The curves fill the chart from its left edge on, and the numbers below it have room.
local function checkAxis(t, what)
  local now, before = getCurves(t)
  local axes, closest = dynoAxes.get(now, before), 1
  t.equal(what .. ": the axis starts with the curves", axes.firstRPM, math.min(now.rpm[1], before and before.rpm[1] or now.rpm[1]))
  t.equal(what .. ": and says where", axes.columns[1].label, string.format("%.0f", axes.firstRPM))
  for i = 2, #axes.columns do closest = math.min(closest, axes.columns[i].share - axes.columns[i - 1].share) end
  t.check(what .. ": the numbers of the axis keep apart", #axes.columns > 2 and closest > 0.06, closest)
end

-- The peaks of a curve are those the rest of the window shows.
local function checkNow(t, what)
  local curve, figures = simpleTune_dyno.getNow(t.state()), t.state().result
  if not t.check(what .. ": a curve", curve) then return end
  t.near(what .. ": peak power", curve.peakPower, figures.power, 0.005)
  t.near(what .. ": peak torque", curve.peakTorque, figures.torque, 0.005)
  t.check(what .. ": enough points", curve.count > 20 and curve.count < 130, curve.count)
  checkAxis(t, what)
end

-- Drives with gear changes and a lift, and notes on every frame the revs on the chart and the
-- curves that are drawn. Nothing but the revs may move, and those without jumps.
local function checkDrive(t, what)
  local smoothRevs = require("simpleTune/ui/smoothRevs")
  local original, now, before = smoothRevs.get, getCurves(t)
  local frames, moves, longest, last, lastLive, longestSent, isCalm = 0, 0, 0, nil, nil, 0, true
  smoothRevs.get = function(live)
    local shown = original(live)
    local newNow, newBefore = getCurves(t)
    isCalm = isCalm and newNow == now and newBefore == before
    if shown and last then
      frames = frames + 1
      if shown ~= last then moves = moves + 1 end
      longest = math.max(longest, math.abs(shown - last))
    end
    if live and lastLive then longestSent = math.max(longestSent, math.abs(live.rpm - lastLive)) end
    last, lastLive = shown, live and live.rpm
    return shown
  end
  local ok, err = pcall(function()
    t.drive(4)
    t.drive(2)
  end)
  smoothRevs.get = original
  if not ok then error(err, 0) end
  t.note(string.format("%s: %d frames, the revs moved on %d of them, by %.0f RPM at most (the car sent steps of %.0f)", what, frames, moves, longest, longestSent))
  t.check(what .. ": the curves stay as they are", isCalm)
  t.check(what .. ": the revs move steadily", moves > frames * 0.5 and longest < longestSent * 0.6, longest)
end

return {
  {name = "Dyno: the curve follows the sliders, the stock car stays", run = function(t)
    t.spawn("covet", "turbo")
    simpleTune_dyno.onDeserialized({}) -- nothing left of an earlier run
    t.rebuild("the same car again", function() core_vehicles.replaceVehicle("covet", {config = "vehicles/covet/turbo.pc"}) end)
    t.tab("dyno")
    local stock, before = getCurves(t)
    checkNow(t, "stock")
    t.near("the curve starts at idle", stock.rpm[1], t.car("return powertrain.getDevice('mainEngine').idleRPM"), 0.01)
    t.check("nothing to compare with yet", before == nil)
    t.shot("dyno stock car")
    t.tune({power = 1.5})
    checkNow(t, "power at 150 %")
    local now, isOriginal
    now, before, isOriginal = getCurves(t)
    t.check("the stock car is there to compare with", before and isOriginal)
    t.near("it is the one from before", before.peakPower, stock.peakPower, 0.005)
    t.near("150 % against stock", now.peakPower, before.peakPower * 1.5, 0.01)
    t.click("##simpleTuneDynoChart", 0.6)
    t.shot("dyno tuned, mouse on the chart")
    t.releaseMouse()
    checkDrive(t, "turbo")
    t.shot("dyno after driving")
    t.car("input.event('brake', 0, 2) obj:requestReset(RESET_PHYSICS)")
    t.sleep(1)
    now, before = getCurves(t)
    t.near("the same curve after a reset", now.peakPower, stock.peakPower * 1.5, 0.01)
    t.check("the stock car after a reset", before)
    t.tune({revLimit = 6500, power = 1})
    now, before = getCurves(t)
    t.check("a rev limit is a change too", before and now.rpm[now.count] < before.rpm[before.count])
    t.tune(nil)
    t.check("back at stock there is nothing to compare", select(2, getCurves(t)) == nil)
  end},
  {name = "Dyno: before and after an engine swap", run = function(t)
    local vehicleId, stock = t.state().vehicleId, getCurves(t)
    local engine = t.pickEngine()
    if not t.check("an engine to swap in", engine) then return end
    t.tab("dyno")
    t.rebuild("the swap", function() simpleTune_swapper.swap(vehicleId, engine) end)
    local now, before, isOriginal = getCurves(t)
    checkNow(t, "swapped")
    t.check("still the same stock car", before and isOriginal and dynoCurves.isSame(before, stock))
    t.check("a stronger curve", now.peakPower > stock.peakPower)
    t.shot("dyno swap")
    simpleTune_dyno.onDeserialized({}) -- as if the car had come with this engine
    t.check("nothing to compare a car with that came swapped", select(2, getCurves(t)) == nil)
    t.tune({power = 1.2})
    now, before, isOriginal = getCurves(t)
    t.check("then it is the engine without a tune", before and isOriginal == false)
    t.near("120 % against no tune", now.peakPower, before.peakPower * 1.2, 0.01)
    t.shot("dyno without tune")
    t.tune(nil)
    t.rebuild("the own engine", function() simpleTune_swapper.restore(vehicleId) end)
    t.near("the own curve again", getCurves(t).peakPower, stock.peakPower, 0.01)
  end},
  {name = "Dyno: electric motors, another car and no engine", run = function(t)
    t.spawn("vivace", "vivace_E")
    t.tab("dyno")
    checkNow(t, "electric")
    t.equal("a motor's curve starts at 0 RPM", getCurves(t).rpm[1], 0)
    t.check("the last car is forgotten", select(2, getCurves(t)) == nil)
    t.tune({power = 1.3})
    checkDrive(t, "electric")
    t.shot("dyno electric")
    t.tune(nil)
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
    local now, before = getCurves(t)
    checkNow(t, "with the kit")
    t.check("the kit adds power", before and now.peakPower > before.peakPower * 1.05)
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
