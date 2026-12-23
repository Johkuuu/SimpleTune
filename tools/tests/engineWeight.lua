-- SimpleTune: the weight of a swapped engine. Takes about 8 minutes, as cars are driven with
-- much lighter and much heavier engines than their own. Needs a dry road.

-- The whole car without its fuel, which weighs more or less with another engine, and the
-- engine as the physics have it. Then whether anything has come apart, and how far the
-- engine's beams are from their length at rest.
local readCar = [[
  local part
  for _, row in pairs(v.data.powertrain) do if row.name == "mainEngine" then part = row.partOrigin end end
  local r = {part = part, mass = 0, engine = 0, broken = 0, stretch = 0, speed = electrics.values.wheelspeed or 0}
  local own = {}
  for _, node in pairs(v.data.nodes) do
    r.mass = r.mass + node.nodeWeight
    if node.partOrigin == part then own[node.cid], r.engine = true, r.engine + obj:getNodeMass(node.cid) end
  end
  for _, beam in pairs(v.data.beams) do
    if obj:beamIsBroken(beam.cid) then r.broken = r.broken + 1
    elseif own[beam.id1] and own[beam.id2] then
      r.stretch = math.max(r.stretch, math.abs(obj:getBeamLength(beam.cid) / obj:getBeamRestLength(beam.cid) - 1))
    end
  end
  local e = powertrain.getDevice("mainEngine")
  r.rpm, r.idle, r.damage = e.outputAV1 * 30 / math.pi, e.idleRPM, beamstate.damage
  r.height = obj:getPosition().z
  return r]]

local function getCar(t) return t.car(readCar) end

local function find(t, folder, part)
  t.loadCatalog()
  for _, engine in ipairs(simpleTune_catalog.getEngines()) do
    if engine.folder == folder and engine.part == part then return engine end
  end
  error("no engine " .. folder .. "/" .. part, 0)
end

local function swap(t, engine)
  local vehicleId = t.state().vehicleId
  local info = t.rebuild("engine " .. engine.part, function() simpleTune_swapper.swap(vehicleId, engine) end)
  t.check(engine.part .. ": applied", info.swap and info.swap.applied)
  t.sleep(3)
  return info
end

local function restore(t)
  local vehicleId = t.state().vehicleId
  local info = t.rebuild("the own engine", function() simpleTune_swapper.restore(vehicleId) end)
  t.check("no swap any more", info.swap == nil)
  t.sleep(3)
end

local function drive(t, what, seconds, isTooWeak)
  local start = getCar(t)
  t.drive(seconds)
  local fast = getCar(t)
  t.wait(what .. ": it stops", function() return getCar(t).speed < 0.5 end, 40)
  t.sleep(1)
  local after = getCar(t)
  t.note(string.format("%s: %.0f kg, engine %.0f kg, %.0f km/h after %d s, broken beams %d -> %d, stretch %.2f %% -> %.2f %%, height %.3f, damage %.0f",
    what, start.mass, start.engine, fast.speed * 3.6, seconds, start.broken, after.broken, start.stretch * 100, after.stretch * 100, start.height, after.damage))
  if not isTooWeak then t.check(what .. ": it drives", fast.speed > 1.5, fast.speed) end
  t.check(what .. ": the engine still runs", after.rpm > after.idle * 0.6, after.rpm)
  return start, after
end

-- A low car with a truck engine hits the ground with its floor when it lands.
local mostBroken = 40

-- Throws the car about 80 cm into the air and lets it land. A heavier engine may do more
-- damage, but nothing may tear itself apart.
local function jump(t, what)
  local vehicle = getPlayerVehicle(0)
  vehicle:applyClusterVelocityScaleAdd(vehicle:getRefNodeId(), 1, 0, 0, 4)
  t.sleep(4)
  local car = getCar(t)
  t.note(string.format("%s, after a jump: broken beams %d, stretch %.2f %%, height %.3f, damage %.0f", what, car.broken, car.stretch * 100, car.height, car.damage))
  return car
end

-- isInFront: the car has its engine over the front wheels.
-- engines: {folder, part} of each one to fit, isTooWeak = true if it can't move this car
-- Its part file adds the weight of the gearbox to it.
local unknownWeight = {["wl40/wl40_engine"] = true}

local function checkCar(model, config, isInFront, engines)
  return {name = "Engine weight: " .. model .. " " .. config, run = function(t)
    t.loadCatalog()
    t.spawn(model, config)
    t.sleep(3)
    local own, ownAfter = drive(t, config .. ", its own engine", 6)
    local ownFront = t.state().info.body.weight.frontShare
    local ownJump = jump(t, config .. ", its own engine")
    for _, donor in ipairs(engines) do
      local engine = find(t, donor[1], donor[2])
      local what = config .. " with " .. engine.part
      local info = swap(t, engine)
      local weight = info.swap.weight
      if t.check(what .. ": the weights are known", weight) then
        local start, after = drive(t, what, 6, donor.isTooWeak)
        t.near(what .. ": the own engine", weight.own, own.engine, 0.001)
        t.near(what .. ": the new engine", weight.new, engine.weight, 0.001)
        t.near(what .. ": the engine's weight in the car", start.engine, engine.weight, 0.001)
        t.near(what .. ": the car", start.mass, own.mass + engine.weight - own.engine, 0.001)
        t.check(what .. ": nothing breaks", after.broken <= math.max(own.broken, ownAfter.broken), after.broken)
        t.check(what .. ": the engine keeps its shape", after.stretch < own.stretch + 0.01, after.stretch)
        local front = info.body.weight.frontShare
        t.note(string.format("%s: %.1f %% on the front wheels, %.1f %% with its own engine", what, front * 100, ownFront * 100))
        if isInFront then t.check(what .. ": the weight changes at the front", (front > ownFront) == (weight.new > weight.own), front) end
        local landed = jump(t, what)
        t.check(what .. ": it survives a jump", landed.broken <= ownJump.broken + mostBroken, landed.broken)
      end
    end
    restore(t)
    t.near("the own weight again", getCar(t).mass, own.mass, 0.002)
  end}
end

local covet, v10, truck = {"covet", "covet_engine_dohc"}, {"scintilla", "scintilla_engine_5.0_v10"}, {"us_semi", "us_semi_engine_V8"}
local small, diesel = {"utv", "utv_engine_i3_900"}, {"common", "pickup_engine_v8_6.0_diesel"}

return {
  {name = "Engine weight: known for every engine", run = function(t)
    t.loadCatalog()
    local donorResolver = require("simpleTune/swap/donorResolver")
    local count, unknown = 0, 0
    for i, engine in ipairs(simpleTune_catalog.getEngines()) do
      if engine.weight then
        count = count + 1
        t.check(engine.id .. ": a sensible weight", engine.weight > 20 and engine.weight < 3000, engine.weight)
        local ok, donor = pcall(donorResolver.resolve, engine.folder, engine.part)
        if t.check(engine.id .. ": can be built", ok, donor) then t.near(engine.id .. ": the same weight", donor.weight, engine.weight, 1e-6) end
      else
        unknown = unknown + 1
        if not engine.isTraffic then t.note("not known: " .. engine.id) end
        t.check(engine.id .. ": only a traffic or mod engine has none", engine.isTraffic or engine.mod or unknownWeight[engine.id])
      end
      if i % 5 == 0 then t.frames() end
    end
    t.note(string.format("%d engines with a weight, %d without", count, unknown))
  end},
  {name = "Engine weight: the pages", run = function(t)
    t.loadCatalog()
    t.spawn("covet", "turbo")
    t.tab("engine")
    t.shot("engine weight list")
    swap(t, find(t, unpack(v10)))
    t.tab("engine")
    t.shot("engine weight swapped")
    t.tab("body")
    t.shot("engine weight body page")
    local getMass = "local mass = 0 for _, node in pairs(v.data.nodes) do mass = mass + obj:getNodeMass(node.cid) end return mass"
    local before = t.car(getMass)
    simpleTune_bodyTuner.change({weight = 1.2})
    t.sleep(2.5)
    t.check("the weight slider works on top", t.car(getMass) > before * 1.1, t.car(getMass))
    simpleTune_bodyTuner.reset()
    t.sleep(1)
    t.near("and goes back", t.car(getMass), before, 0.002)
    swap(t, find(t, "simple_traffic", "simple_traffic_etk800_engine"))
    t.check("an engine of unknown weight changes nothing", t.state().info.swap.weight == nil)
    t.tab("engine")
    t.shot("engine weight unknown")
    restore(t)
  end},
  checkCar("covet", "15zxi_M", true, {v10, small, diesel, truck}),
  checkCar("etk800", "844_250_A", true, {small, v10, truck}),
  checkCar("autobello", "110a_m", false, {covet, v10, diesel}),
  checkCar("bolide", "350", false, {small, diesel, truck}),
  checkCar("pickup", "d15_4wd_A", true, {small, truck}),
  checkCar("us_semi", "tc83_longhaul", true, {{small[1], small[2], isTooWeak = true}, v10})
}
