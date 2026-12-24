-- SimpleTune: the gearbox swap. Takes about 10 minutes, as every type of gearbox is
-- driven in cars that came with every other type. Needs a dry road.

local donors = {
  {"common", "etk_transmission_6M", "manualGearbox"}, {"common", "etk_transmission_8A", "automaticGearbox"},
  {"sbr", "sbr_transaxle_7DCT", "dctGearbox"}, {"covet", "covet_transmission_5M_sequential", "sequentialGearbox"},
  {"sunburst2", "sunburst2_transaxle_CVT", "cvtGearbox"}
}

local readCar = [[
  local g, e = powertrain.getDevice("gearbox"), powertrain.getDevice("mainEngine")
  local ratios = {}
  for gear = 1, g.gearRatios and g.maxGearIndex or 0 do ratios[gear] = g.gearRatios[gear] end
  local c = powertrain.getDevice("torqueConverter") or powertrain.getDevice("clutch")
  return {type = g.type, ratios = ratios, gear = g.gearIndex or 0, coupling = c and c.type, input = g.inputName, speed = electrics.values.wheelspeed or 0,
    rpm = e.outputAV1 * 30 / math.pi, idle = e.idleRPM, maxRPM = e.maxRPM, stalled = e.isStalled == true, lockTorque = g.lockTorque or c and c.lockTorque}]]

local function getCar(t) return t.car(readCar) end

local function find(t, folder, part)
  t.loadCatalog()
  local gearbox = simpleTune_catalog.findGearbox(folder, part)
  if not gearbox then error("no gearbox " .. folder .. "/" .. part, 0) end
  return gearbox
end

local function swap(t, folder, part)
  local gearbox, vehicleId = find(t, folder, part), t.state().vehicleId
  local info = t.rebuild("gearbox " .. part, function() simpleTune_swapper.swapGearbox(vehicleId, gearbox) end)
  t.check(part .. ": applied", info.gearboxSwap and info.gearboxSwap.applied)
  return info, gearbox
end

local function restore(t)
  local vehicleId = t.state().vehicleId
  local info = t.rebuild("the own gearbox", function() simpleTune_swapper.restoreGearbox(vehicleId) end)
  t.check("no swap any more", info.gearboxSwap == nil)
end

local function checkBox(t, what, gearbox)
  local car = getCar(t)
  t.equal(what .. ": type", car.type, gearbox.gearboxType)
  if gearbox.ratios then
    t.equal(what .. ": number of gears", #car.ratios, gearbox.gears)
    for gear, ratio in ipairs(gearbox.ratios) do t.near(what .. ": gear " .. gear, car.ratios[gear], ratio, 0.001) end
  end
  return car
end

-- Full throttle from a standstill, then to a stop. The engine must pull the car away, shift
-- up, stay within its revs and keep running.
local function checkDrive(t, what, seconds, slowest)
  t.sleep(1)
  t.drive(0)
  t.car('input.event("brake", 0, 2) input.event("throttle", 1, 2)')
  local clock, highest, first, last, downs, gears, speeds = hptimer(), 0, nil, nil, 0, {}, {}
  while clock:stop() / 1000 < seconds do
    local car = getCar(t)
    highest = math.max(highest, car.rpm / car.maxRPM)
    first = first or car.gear > 0 and car.gear or nil
    if car.gear > 0 and car.gear ~= last then
      if last and car.gear < last then downs = downs + 1 end
      last = car.gear
      table.insert(gears, last)
    end
    speeds[math.floor(clock:stop() / 1000)] = math.floor(car.speed * 3.6)
  end
  local car = getCar(t)
  t.car('input.event("throttle", 0, 2) input.event("brake", 1, 2)')
  t.note(string.format("%s: gears %s, km/h per second %s, highest revs %.0f %%", what, table.concat(gears, " "), table.concat(speeds, " "), highest * 100))
  t.check(what .. ": it drives", car.speed > slowest, car.speed)
  t.check(what .. ": the revs stay in range", highest < 1.12, highest)
  if #car.ratios > 0 then
    t.check(what .. ": it shifts up", #gears > 1, table.concat(gears, " "))
    t.check(what .. ": it does not hunt", downs <= 1, table.concat(gears, " "))
  end
  t.wait(what .. ": it stops", function() return getCar(t).speed < 0.5 end, 20)
  t.sleep(1)
  car = getCar(t)
  t.check(what .. ": the engine still runs", car.rpm > car.idle * 0.6 and not car.stalled, car.rpm)
end

local function checkCar(model, config, slowest)
  return {name = "Gearbox: every type in " .. model .. " " .. config, run = function(t)
    t.loadCatalog()
    t.spawn(model, config)
    local own = getCar(t)
    checkDrive(t, config .. ", its own " .. own.type, 8, slowest)
    for _, donor in ipairs(donors) do
      local _, gearbox = swap(t, donor[1], donor[2])
      local what = config .. " with " .. donor[2]
      checkBox(t, what, gearbox)
      checkDrive(t, what, 8, slowest)
    end
    restore(t)
    local after = getCar(t)
    t.equal("own type again", after.type, own.type)
    t.equal("own ratios again", table.concat(after.ratios, " "), table.concat(own.ratios, " "))
    t.near("own clutch again", after.lockTorque or 0, own.lockTorque or 0, 0.001)
  end}
end

return {
  {name = "Gearbox: every one in the list can be built", run = function(t)
    t.loadCatalog()
    local gearboxDonor = require("simpleTune/swap/gearboxDonor")
    local counts, listed = {}, 0
    for i, gearbox in ipairs(simpleTune_catalog.getGearboxes()) do
      local ok, donor = pcall(gearboxDonor.resolve, gearbox.folder, gearbox.part)
      if t.check(gearbox.id .. " can be built", ok, donor) then
        t.equal(gearbox.id .. ": type", donor.gearbox.type, gearbox.gearboxType)
        local ratios = donor.sections.gearbox.gearRatios
        for gear, ratio in ipairs(gearbox.ratios or {}) do
          t.near(gearbox.id .. ": gear " .. gear, ratios[#ratios - gearbox.gears + gear], ratio, 0.001)
        end
      end
      counts[gearbox.gearboxType] = (counts[gearbox.gearboxType] or 0) + 1
      if not gearbox.isDuplicate and not gearbox.isTraffic then listed = listed + 1 end
      if gearbox.gears and not gearbox.ratios then t.note("ratios not known: " .. gearbox.id) end
      if i % 5 == 0 then t.frames() end
    end
    t.note(string.format("%d gearboxes, %d without traffic and duplicates: %s", #simpleTune_catalog.getGearboxes(), listed, serialize(counts)))
  end},
  {name = "Gearbox: shift code that only its own car has", run = function(t)
    t.loadCatalog()
    local gearboxDonor = require("simpleTune/swap/gearboxDonor")
    local function getLogic(gearbox, model)
      local ok, donor = pcall(gearboxDonor.resolve, gearbox.folder, gearbox.part, model)
      if not ok then return nil end
      return donor.sections.vehicleController.shiftLogicName, donor.sections.vehicleController.automaticModes
    end
    local withModes = 0
    local first, count = nil, 0
    for i, gearbox in ipairs(simpleTune_catalog.getGearboxes()) do
      local own, ownModes = getLogic(gearbox, gearbox.folder)
      local logic, modes = getLogic(gearbox, "covet")
      if own and not logic then
        count, first = count + 1, first or gearbox
        t.check("only gearboxes of mods bring such code", gearbox.mod, gearbox.id .. ": " .. tostring(own))
        t.check("its modes stay out as well", modes == nil, gearbox.id)
      else
        if ownModes then withModes = withModes + 1 end
        if modes ~= ownModes then t.equal(gearbox.id .. ": all others keep their modes", modes, ownModes) end
      end
      if i % 5 == 0 then t.frames() end
    end
    t.check("others do have modes of their own", withModes > 0)
    t.note(string.format("%d gearboxes with code of their own car, %d others with modes", count, withModes))
    if not first then return end
    t.spawn("covet", "turbo")
    checkBox(t, first.id, select(2, swap(t, first.folder, first.part)))
    checkDrive(t, "covet with " .. first.id, 8, 8)
  end},
  {name = "Gearbox: a CVT that only has a map of its revs", run = function(t)
    local vehicle = {mainEngine = {idleRPM = 800}, gearbox = {}, vehicleController = {}}
    local map = {{"throttle", 0, 1}, {0, 2000, 2500}, {1, 5000, 6000}}
    local donor = {gearbox = {type = "cvtGearbox"}, sections = {vehicleController = {cvtTargetRPMMap = map}}}
    require("simpleTune/swap/shiftMatch").apply(vehicle, donor, {redline = 4000}, true)
    local controller = vehicle.vehicleController
    t.near("the highest revs of the map suit the engine", controller.cvtTargetRPMMap[3][3], 3720)
    t.near("and so do those for the code that reads no map", controller.cvtHighRPM, 3720)
    t.check("the lowest are above idle", (controller.cvtLowRPM or 0) > 800, controller.cvtLowRPM)
  end},
  {name = "Gearbox: the page and its buttons", run = function(t)
    t.loadCatalog()
    t.spawn("covet", "turbo")
    t.tab("gearbox")
    t.shot("gearbox list")
    local own, first = getCar(t), nil
    for _, gearbox in ipairs(simpleTune_catalog.getGearboxes()) do
      if not first and not gearbox.isTraffic and not gearbox.isDuplicate and not gearbox.mod then first = gearbox end
    end
    t.click(first.displayName .. "##" .. first.id)
    t.rebuild("the click on Swap gearbox", function() t.click("Swap gearbox") end)
    t.equal("the clicked one", t.state().info.gearboxSwap and t.state().info.gearboxSwap.id, first.id)
    checkBox(t, "clicked", first)
    t.shot("gearbox swapped")
    t.tab("drivetrain")
    t.shot("gearbox drivetrain page")
    t.tab("gearbox")
    t.rebuild("the click on Restore original", function() t.click("Restore original") end)
    t.equal("own type again", getCar(t).type, own.type)
    t.spawn("vivace", "vivace_E")
    t.tab("gearbox")
    t.shot("gearbox electric")
  end},
  {name = "Gearbox: engine swap, builds and codes", run = function(t)
    local engine = t.pickEngine()
    t.spawn("covet", "turbo")
    local vehicleId, own = t.state().vehicleId, getCar(t)
    local _, gearbox = swap(t, "common", "etk_transmission_8A")
    t.rebuild("the engine", function() simpleTune_swapper.swap(vehicleId, engine) end)
    checkBox(t, "with another engine", gearbox)
    checkDrive(t, "covet with " .. engine.id, 6, 8)
    simpleTune_tuner.change({gear2 = gearbox.ratios[2] * 1.2})
    t.sleep(0.5)
    t.near("own ratio of a gear", getCar(t).ratios[2], gearbox.ratios[2] * 1.2, 0.01)
    t.rebuild("the own engine", function() simpleTune_swapper.restore(vehicleId) end)
    checkBox(t, "with the own engine", {gearboxType = gearbox.gearboxType})

    local buildCode = require("simpleTune/share/buildCode")
    local setup = buildCode.toSetup(buildCode.fromSetup({name = "Box", engine = "x", settings = simpleTune_tuner.getSettings(), build = simpleTune_builds.getCurrent()}))
    t.equal("a code carries it", setup.build.gearbox and setup.build.gearbox.id, gearbox.id)
    restore(t)
    local stock = simpleTune_builds.getCurrent()
    t.check("a stock build has none", stock.gearbox == nil)
    t.rebuild("the build", function() t.check("it loads", not simpleTune_builds.load(setup.build, setup.settings)) end)
    t.sleep(1)
    t.equal("the build brings it", getCar(t).type, gearbox.gearboxType)
    t.near("and its own ratio", getCar(t).ratios[2], gearbox.ratios[2] * 1.2, 0.01)
    t.rebuild("the stock build", function() simpleTune_builds.load(stock, {}) end)
    t.equal("a stock build takes it out", getCar(t).type, own.type)
    setup.build.gearbox.part = "not_there"
    local message
    t.rebuild("a build with a gearbox that is gone", function() message = simpleTune_builds.load(setup.build, {}) end)
    t.check("says so", type(message) == "string" and message:find("gearbox"), message)
    setup.build.gearbox.part = gearbox.part

    t.spawn("etki", "2400_M")
    t.rebuild("the build on another car", function() simpleTune_builds.load(setup.build, setup.settings) end)
    t.equal("another car gets it too", getCar(t).type, gearbox.gearboxType)
    checkDrive(t, "another car", 6, 6)
  end},
  {name = "Gearbox: one of the car's own takes its place", run = function(t)
    t.spawn("covet", "turbo")
    swap(t, "common", "etk_transmission_8A")
    local box, other
    for _, slot in ipairs(simpleTune_drivetrain.getShownSlots()) do
      if slot.category == "gearbox" then box = slot end
    end
    for _, option in ipairs(box and box.options or {}) do
      if option.part ~= box.chosen and option.part ~= "" then other = other or option end
    end
    if not t.check("another gearbox of the car", other) then return end
    t.note("fitted: " .. other.part)
    t.rebuild("the car's other gearbox", function() simpleTune_drivetrain.fit(box, other) end)
    t.check("no swap any more", t.state().info.gearboxSwap == nil)
    checkBox(t, "the car's other gearbox", simpleTune_catalog.findGearbox("covet", other.part))
  end},
  {name = "Gearbox: one that does not exist", run = function(t)
    t.spawn("covet", "turbo")
    local own, vehicleId = getCar(t), t.state().vehicleId
    t.expectLog("Could not swap to gearbox")
    local info = t.rebuild("the swap", function()
      simpleTune_swapper.swapGearbox(vehicleId, {id = "covet/none", folder = "covet", part = "none", displayName = "None"})
    end)
    t.check("not applied", info.gearboxSwap and not info.gearboxSwap.applied)
    t.equal("the own one is in", getCar(t).type, own.type)
    t.tab("gearbox")
    t.shot("gearbox failed")
    restore(t)
  end},
  checkCar("covet", "turbo", 10),
  checkCar("etk800", "844_250_A", 10),
  checkCar("vivace", "vivace_S_270_DCT", 10),
  checkCar("sunburst2", "base_CVT", 8),
  checkCar("us_semi", "tc83_longhaul", 3),
  {name = "Gearbox: from a car of a very different size", run = function(t)
    local cases = {
      {"covet", "turbo", "us_semi", "us_semi_transmission_5A", 4}, {"covet", "turbo", "citybus", "citybus_transmission_6A", 4},
      {"covet", "turbo", "atv", "atv_transmission", 4}, {"us_semi", "tc83_longhaul", "atv", "atv_transmission", 1.5},
      {"us_semi", "tc83_longhaul", "covet", "covet_transmission_4A", 1.5}, {"etk800", "844_250_A", "utv", "utv_transmission_cvt", 4}
    }
    for _, pair in ipairs(cases) do
      t.spawn(pair[1], pair[2])
      local _, gearbox = swap(t, pair[3], pair[4])
      local what = pair[1] .. " with " .. pair[4]
      checkBox(t, what, gearbox)
      checkDrive(t, what, 8, pair[5])
    end
  end}
}
