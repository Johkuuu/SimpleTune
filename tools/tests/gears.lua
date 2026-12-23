-- SimpleTune: overall gearing and the own ratio of each gear, on every type of gearbox.

local readGearbox = [[
  local g = require("simpleTune/driveline").getGearbox()
  local ratios = {}
  for gear = 1, g.maxGearIndex or 0 do ratios[gear] = g.gearRatios and g.gearRatios[gear] end
  return {type = g.type, ratios = ratios, reverse = g.gearRatios and g.gearRatios[-1], min = g.minGearRatio, max = g.maxGearRatio,
    gear = g.gearIndex, ratio = g.desiredGearRatio or g.gearRatio, speed = electrics.values.wheelspeed}]]

local function getBox(t) return t.car(readGearbox) end

local function getStock(t) return t.state().info.stock.driveline.gears end

-- Shares of the stock ratio for the gears, nil for stock. Returns the ratios that were set.
local function setGears(t, shares, gearing)
  local stock, settings = getStock(t), {gearing = gearing or 1}
  for gear, share in pairs(shares) do settings["gear" .. gear] = stock[gear] * share end
  simpleTune_tuner.resetDrivetrain()
  t.tune(settings)
end

-- The gearbox has the stock ratios times share[gear], and all of them divided by gearing.
local function checkBox(t, what, shares, gearing)
  local box, stock = getBox(t), getStock(t)
  local lowest, highest = math.huge, 0
  for gear, ratio in ipairs(stock) do
    local expected = ratio * (shares[gear] or 1) / (gearing or 1)
    t.near(what .. ": gear " .. gear, box.ratios[gear], expected, 0.0001)
    lowest, highest = math.min(lowest, expected), math.max(highest, expected)
  end
  if box.gear > 0 and box.ratio ~= 0 then t.near(what .. ": the ratio in use", box.ratio, box.ratios[box.gear], 0.0001) end
  t.near(what .. ": the lowest ratio", box.min, lowest, 0.0001)
  t.check(what .. ": the highest ratio", box.max >= highest * 0.9999, box.max)
end

local function restart(t)
  t.car('obj:requestReset(RESET_PHYSICS) return 1')
  t.sleep(1.5)
end

local readShiftPoints = [[
  local find = require("simpleTune/upvalues").find
  local points, copy = find(find(controller.mainController.vehicleActivated, "sendShiftPointDebugData"), "shiftPoints"), {}
  for gear, values in pairs(points) do
    if gear > 0 then copy[gear] = {highUp = values.highShiftUpAV, lowUp = values.lowShiftUpAV, highDown = values.highShiftDownAV, lowDown = values.lowShiftDownAV} end
  end
  return copy]]

-- After a shift up the revs must be above the point to shift back down, for each step that is
-- bigger than the stock one.
local function checkShiftPoints(t, what, shares)
  local points, box = t.car(readShiftPoints), getBox(t)
  for gear = 1, #box.ratios - 1 do
    if (shares[gear + 1] or 1) < (shares[gear] or 1) then
      local step = box.ratios[gear + 1] / box.ratios[gear]
      for _, kind in ipairs({"high", "low"}) do
        local after, down = points[gear][kind .. "Up"] * step, points[gear + 1][kind .. "Down"]
        t.check(string.format("%s: gear %d stays in after a shift up (%s)", what, gear + 1, kind), after > down, after .. " " .. down)
      end
    end
  end
  return points
end

-- Throttle for some seconds. Returns the gears it went through and how often it went down.
local function drive(t, seconds, throttle)
  t.drive(0)
  t.car('input.event("brake", 0, 2) input.event("throttle", ' .. throttle .. ', 2)')
  local clock, gears, downs, last = hptimer(), {}, 0, nil
  while clock:stop() / 1000 < seconds do
    local box = getBox(t)
    if box.gear ~= last and box.gear > 0 then
      if last and box.gear < last then downs = downs + 1 end
      table.insert(gears, box.gear)
      last = box.gear
    end
  end
  local speed = getBox(t).speed
  t.car('input.event("throttle", 0, 2) input.event("brake", 1, 2)')
  return gears, downs, speed
end

-- The same drive with stock gears, a much longer 2nd gear and close gears.
local function checkDrive(t, name, model, config, boxType)
  t.spawn(model, config)
  t.equal(name .. ": gearbox type", getBox(t).type, boxType)
  local stockPoints = t.car(readShiftPoints)
  local cases = {{"stock", {}}, {"long 2nd", {[2] = 0.62}}, {"close", {[1] = 0.7, [2] = 0.85, [4] = 1.1}}, {"long", {[2] = 0.7, [3] = 0.7, [4] = 0.65}}}
  for _, case in ipairs(cases) do
    local what = name .. ", " .. case[1]
    setGears(t, case[2])
    restart(t)
    checkBox(t, what .. " after a reset", case[2])
    checkShiftPoints(t, what, case[2])
    for _, throttle in ipairs({1, 0.35}) do
      local gears, downs, speed = drive(t, 7, throttle)
      t.note(string.format("%s, throttle %.0f %%: gears %s, %.0f km/h", what, throttle * 100, table.concat(gears, " "), speed * 3.6))
      t.check(what .. ": it drives", speed > (throttle == 1 and 14 or 4), speed)
      if throttle == 1 then t.check(what .. ": it shifts up", #gears > 1) end
      t.check(what .. ": it does not shift back down", downs == 0, table.concat(gears, " "))
      checkBox(t, what .. " while driving", case[2])
      if case[2][2] == 0.62 then
        t.wait(what .. ": it stops", function() return getBox(t).speed < 0.5 end, 20)
        t.sleep(0.5)
        t.check(what .. ": back in 1st gear (or reverse, on the brake) when it stops", math.abs(getBox(t).gear) <= 1, getBox(t).gear)
      end
      restart(t)
    end
  end
  setGears(t, {})
  local points = t.car(readShiftPoints)
  for gear, values in pairs(stockPoints) do
    for key, value in pairs(values) do t.equal(name .. ": stock shift points again", points[gear][key], value) end
  end
end

return {
  {name = "Gears: ratios are set, limited and put back", run = function(t)
    t.spawn("covet", "turbo")
    local before = getBox(t)
    checkBox(t, "stock", {})
    setGears(t, {[2] = 1.2, [5] = 0.8})
    checkBox(t, "two gears", {[2] = 1.2, [5] = 0.8})
    setGears(t, {[2] = 1.2, [5] = 0.8}, 1.25)
    checkBox(t, "with gearing", {[2] = 1.2, [5] = 0.8}, 1.25)
    setGears(t, {[1] = 9, [3] = 0.01})
    checkBox(t, "limited", {[1] = 1.6, [3] = 0.6})
    t.near("reverse stays", getBox(t).reverse, before.reverse, 0.0001)
    simpleTune_tuner.change({gear2 = 0 / 0, gear3 = "x", gear99 = 2})
    t.check("nonsense is left out", not simpleTune_tuner.getSettings().gear3 and not simpleTune_tuner.getSettings().gear99)
    simpleTune_tuner.change({gear4 = getStock(t)[4] + 0.004})
    t.check("the stock ratio is not kept", not simpleTune_tuner.getSettings().gear4)
    setGears(t, {})
    local after = getBox(t)
    for gear, ratio in ipairs(before.ratios) do t.equal("exactly stock, gear " .. gear, after.ratios[gear], ratio) end
    t.equal("exactly stock, lowest", after.min, before.min)
    t.equal("exactly stock, highest", after.max, before.max)
  end},
  {name = "Gears: the slider and the Stock button", run = function(t)
    t.tab("drivetrain")
    t.shot("gears stock")
    t.drag("##simpleTuneSliderGear 2", 0.3, 0.8)
    t.sleep(0.3)
    local stock = getStock(t)
    t.near("the dragged ratio", simpleTune_tuner.getSettings().gear2, stock[2] * 1.4, 0.03)
    checkBox(t, "dragged", {[2] = simpleTune_tuner.getSettings().gear2 / stock[2]})
    simpleTune_tuner.change({gear2 = stock[2] * 0.9, gear3 = stock[2]})
    t.shot("gears wrong order")
    t.scroll("##simpleTuneSliderGear 2", -20) -- the button can be below the edge of the page
    t.shot("gears scrolled down")
    t.click("Stock##drivetrainSliders")
    t.sleep(0.3)
    t.check("nothing left", not simpleTune_tuner.getSettings().gear2 and not simpleTune_tuner.getSettings().gear3)
    checkBox(t, "after Stock", {})
  end},
  {name = "Gears: who keeps them and who doesn't", run = function(t)
    local stock = getStock(t)
    local own = math.floor(stock[2] * 120) / 100
    t.tune({gear2 = own, gearing = 1.1, power = 1.2})
    t.tune(nil)
    t.near("Stock of the engine leaves the gears", simpleTune_tuner.getSettings().gear2, own)
    simpleTune_tuner.setEngine({power = 1.3, gear2 = 1, gear3 = 1})
    t.near("a tune of another car leaves the gears", simpleTune_tuner.getSettings().gear2, own)
    t.check("and brings none", not simpleTune_tuner.getSettings().gear3)

    local buildCode = require("simpleTune/share/buildCode")
    local setup = buildCode.toSetup(buildCode.fromSetup({name = "Gears", engine = t.state().info.displayName,
      settings = simpleTune_tuner.getSettings(), build = simpleTune_builds.getCurrent()}))
    t.near("a build code carries them", setup.settings.gear2, own)

    local box, other
    for _, slot in ipairs(simpleTune_drivetrain.getShownSlots()) do
      if slot.category == "gearbox" then box = slot end
    end
    for _, option in ipairs(box and box.options or {}) do
      if option.part ~= box.chosen and option.part ~= "" then other = other or option end
    end
    if not t.check("another gearbox", other) then return end
    t.rebuild("another gearbox", function() simpleTune_drivetrain.fit(box, other) end)
    if table.concat(getStock(t), " ") == table.concat(stock, " ") then
      t.note("the other gearbox has the same ratios")
    else
      t.check("another gearbox starts from stock", not simpleTune_tuner.getSettings().gear2)
      checkBox(t, "another gearbox", {}, 1.1)
    end
    t.rebuild("the build", function() t.check("the build loads", not simpleTune_builds.load(setup.build, setup.settings)) end)
    t.sleep(1)
    t.near("the build brings its gears", simpleTune_tuner.getSettings().gear2, own)
    checkBox(t, "the build", {[2] = own / stock[2]}, 1.1)
  end},
  {name = "Gears: driving a manual", run = function(t) checkDrive(t, "manual", "vivace", "vivace_160_M", "manualGearbox") end},
  {name = "Gears: driving an automatic", run = function(t) checkDrive(t, "automatic", "etk800", "844_250_A", "automaticGearbox") end},
  {name = "Gears: driving a dual clutch", run = function(t) checkDrive(t, "DCT", "vivace", "vivace_S_270_DCT", "dctGearbox") end},
  {name = "Gears: driving a sequential", run = function(t) checkDrive(t, "sequential", "sbr", "track", "sequentialGearbox") end},
  {name = "Gears: a CVT, a truck and an electric car", run = function(t)
    t.spawn("sunburst2", "base_CVT")
    t.tab("drivetrain")
    local before = getBox(t)
    t.equal("CVT: gearbox type", before.type, "cvtGearbox")
    t.tune({gearing = 1.25, gear1 = 3})
    t.near("CVT: gearing works", getBox(t).min, before.min / 1.25, 0.001)
    t.check("CVT: no gears", not simpleTune_tuner.getSettings().gear1)
    t.shot("gears cvt")
    t.spawn("us_semi", "tc83_longhaul")
    t.tab("drivetrain")
    setGears(t, {[1] = 0.8, [5] = 0.9})
    checkBox(t, "truck", {[1] = 0.8, [5] = 0.9})
    t.shot("gears truck")
    t.spawn("vivace", "vivace_E")
    t.tab("drivetrain")
    t.shot("gears electric")
  end}
}
