-- SimpleTune: the weight of a swapped engine. Takes about 5 minutes, as cars are driven with
-- much lighter and much heavier engines than their own. Needs a dry road.

-- The whole car and its engine, whether anything has come apart, and how far the engine's
-- beams are from their length at rest.
local readCar = [[
  local part
  for _, row in pairs(v.data.powertrain) do if row.name == "mainEngine" then part = row.partOrigin end end
  local r = {part = part, mass = 0, engine = 0, broken = 0, stretch = 0, front = 0, rear = 0, speed = electrics.values.wheelspeed or 0}
  local own = {}
  for _, node in pairs(v.data.nodes) do
    local mass = obj:getNodeMass(node.cid)
    r.mass = r.mass + mass
    if node.partOrigin == part then own[node.cid], r.engine = true, r.engine + mass end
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

local function drive(t, what, seconds)
  local start = getCar(t)
  t.drive(seconds)
  local fast = getCar(t)
  t.wait(what .. ": it stops", function() return getCar(t).speed < 0.5 end, 40)
  t.sleep(1)
  local after = getCar(t)
  t.note(string.format("%s: %.0f kg, engine %.0f kg, %.0f km/h after %d s, broken beams %d -> %d, stretch %.2f %% -> %.2f %%, height %.3f, damage %.0f",
    what, start.mass, start.engine, fast.speed * 3.6, seconds, start.broken, after.broken, start.stretch * 100, after.stretch * 100, start.height, after.damage))
  t.check(what .. ": it drives", fast.speed > 1.5, fast.speed)
  t.check(what .. ": the engine still runs", after.rpm > after.idle * 0.6, after.rpm)
  return start, after
end

-- cases: {folder, part} of the engines to fit
local function checkCar(model, config, engines)
  return {name = "Engine weight: " .. model .. " " .. config, run = function(t)
    t.loadCatalog()
    t.spawn(model, config)
    t.sleep(3)
    local own, ownAfter = drive(t, config .. ", its own engine", 6)
    for _, donor in ipairs(engines) do
      local engine = find(t, donor[1], donor[2])
      local what = config .. " with " .. engine.part
      local info = swap(t, engine)
      local weight = info.swap.weight
      if t.check(what .. ": the weights are known", weight) then
        local start, after = drive(t, what, 6)
        t.near(what .. ": the own engine", weight.own, own.engine, 0.001)
        t.near(what .. ": the new engine", weight.new, engine.weight, 0.001)
        t.near(what .. ": the engine's weight in the car", start.engine, engine.weight, 0.001)
        t.near(what .. ": the car", start.mass, own.mass + engine.weight - own.engine, 0.002)
        t.check(what .. ": nothing breaks", after.broken <= math.max(own.broken, ownAfter.broken), after.broken)
        t.check(what .. ": the engine keeps its shape", after.stretch < 0.02, after.stretch)
      end
    end
    restore(t)
    t.near("the own weight again", getCar(t).mass, own.mass, 0.002)
  end}
end

local covet, v10, truck = {"covet", "covet_engine_dohc"}, {"scintilla", "scintilla_engine_5.0_v10"}, {"us_semi", "us_semi_engine_V8"}
local small, diesel = {"common", "pigeon_engine_i3_550"}, {"common", "pickup_engine_v8_6.0_diesel"}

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
        if t.check(engine.id .. ": can be built", ok, donor) then t.equal(engine.id .. ": the same weight", donor.weight, engine.weight) end
      else
        unknown = unknown + 1
        if not engine.isTraffic then t.note("not known: " .. engine.id) end
        t.check(engine.id .. ": only a traffic or mod engine has none", engine.isTraffic or engine.mod)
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
    local before = getCar(t).mass
    simpleTune_bodyTuner.change({weight = 1.2})
    t.sleep(2.5)
    t.check("the weight slider works on top", getCar(t).mass > before * 1.1, getCar(t).mass)
    simpleTune_bodyTuner.reset()
    t.sleep(1)
    t.near("and goes back", getCar(t).mass, before, 0.002)
    swap(t, find(t, "simple_traffic", "simple_traffic_etk800_engine"))
    t.check("an engine of unknown weight changes nothing", t.state().info.swap.weight == nil)
    t.tab("engine")
    t.shot("engine weight unknown")
    restore(t)
  end},
  checkCar("covet", "turbo", {v10, small, diesel, truck}),
  checkCar("etk800", "844_250_A", {small, v10, truck}),
  checkCar("autobello", "110a_m", {covet, v10, diesel}),
  checkCar("bolide", "350", {small, diesel, truck}),
  checkCar("pickup", "d15_4wd_A", {small, truck}),
  checkCar("us_semi", "tc83_longhaul", {small, v10})
}
