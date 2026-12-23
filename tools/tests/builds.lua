-- SimpleTune: builds and swaps that can't be fitted the way they were saved, and what the
-- window says about them. About a minute.

local buildTooltip = require("simpleTune/ui/buildTooltip")
local donorResolver = require("simpleTune/swap/donorResolver")
local gearboxDonor = require("simpleTune/swap/gearboxDonor")

-- Runs action while a function of the mod fails, as for a part the game can't build.
local function whileFailing(module, name, action)
  local original = module[name]
  module[name] = function() error("made to fail by a test", 0) end
  local ok, err = pcall(action)
  module[name] = original
  if not ok then error(err, 0) end
end

local function load(t, what, build, settings)
  local message
  t.rebuild(what, function() message = simpleTune_builds.load(build, settings) end)
  t.sleep(0.5)
  return message
end

local function isStock(name)
  local value = simpleTune_tuner.getSettings()[name]
  return value == nil or value == 1
end

return {
  {name = "Builds: an engine that can't be fitted brings no tune", run = function(t)
    t.loadCatalog()
    t.spawn("covet", "turbo")
    local build = simpleTune_builds.getCurrent()
    t.spawn("etk800", "844_250_A")
    t.expectLog("Could not swap to engine")
    t.expectLog("could not be fitted")
    whileFailing(donorResolver, "resolve", function()
      load(t, "the build", build, {power = 1.5})
      t.check("the swap failed", t.state().info.swap and not t.state().info.swap.applied)
      t.check("the power stays stock", isStock("power"), simpleTune_tuner.getSettings().power)
      t.tab("presets")
      t.shot("builds failed engine")
    end)
    t.check("it loads once the engine works", load(t, "the build again", build, {power = 1.5}) == nil)
    t.near("and then brings its power", simpleTune_tuner.getSettings().power, 1.5)
  end},
  {name = "Builds: a gearbox that can't be fitted brings no gear ratios", run = function(t)
    t.loadCatalog()
    t.spawn("covet", "turbo")
    local gearbox, vehicleId = simpleTune_catalog.findGearbox("common", "etk_transmission_6M"), t.state().vehicleId
    t.rebuild("the gearbox", function() simpleTune_swapper.swapGearbox(vehicleId, gearbox) end)
    local build = simpleTune_builds.getCurrent()
    local settings = {power = 1.5, gear2 = gearbox.ratios[2] * 1.2}
    t.rebuild("the own gearbox", function() simpleTune_swapper.restoreGearbox(vehicleId) end)
    t.expectLog("Could not swap to gearbox")
    t.expectLog("could not be fitted")
    whileFailing(gearboxDonor, "resolve", function() load(t, "a gearbox that fails", build, settings) end)
    t.check("the own box keeps its ratio", isStock("gear2"), simpleTune_tuner.getSettings().gear2)
    t.near("the engine's tune is used", simpleTune_tuner.getSettings().power, 1.5)
    build.gearbox.part = "not_there"
    local message = load(t, "a gearbox that is gone", build, settings)
    t.check("says so", type(message) == "string" and message:find("gearbox"), message)
    t.check("the own box keeps its ratio then too", isStock("gear2"), simpleTune_tuner.getSettings().gear2)
  end},
  {name = "Builds: a kit that is gone is left out", run = function(t)
    t.loadCatalog()
    t.spawn("covet", "15zxi_M")
    local build = simpleTune_builds.getCurrent()
    build.kits = {turbocharger = {id = "covet/not_there", folder = "covet", part = "not_there", name = "Gone"}}
    local message = load(t, "the build", build, {})
    t.check("says so", type(message) == "string" and message:find("kit"), message)
    t.check("no kit in the car", simpleTune_boostKits.getCurrent() == nil)
  end},
  {name = "Builds: an engine the list doesn't know stays in its own model", run = function(t)
    t.loadCatalog()
    t.spawn("covet", "turbo")
    local build = simpleTune_builds.getCurrent()
    build.ownEngine = nil
    t.check("the same model takes it", load(t, "the same model", build, {}) == nil)
    t.spawn("etk800", "844_250_A")
    local info = t.state().info
    local message = simpleTune_builds.load(build, {power = 1.5})
    t.check("another one says why not", type(message) == "string" and message:find("engine"), message)
    t.sleep(1)
    t.check("and is left alone", t.state().info == info and isStock("power"))
  end},
  {name = "Builds: a swap that failed can be tried again", run = function(t)
    t.loadCatalog()
    t.spawn("covet", "turbo")
    t.tab("engine")
    local first
    for _, engine in ipairs(simpleTune_catalog.getEngines()) do
      if not first and not engine.isTraffic and not engine.isDuplicate and not engine.mod then first = engine end
    end
    t.click(first.displayName .. "##" .. first.id)
    t.expectLog("Could not swap to engine")
    whileFailing(donorResolver, "resolve", function() t.rebuild("a swap that fails", function() t.click("Swap engine") end) end)
    t.check("it failed", t.state().info.swap and not t.state().info.swap.applied)
    t.shot("builds failed swap")
    t.rebuild("the second try", function() t.click("Swap engine") end)
    t.check("now it is in", t.state().info.swap and t.state().info.swap.applied)
  end},
  {name = "Builds: the tooltip names what is changed", run = function(t)
    local text = buildTooltip.get({name = "A", engine = "B", settings = {power = 1, turboPSI = 20, superchargerPSI = 9, revDrop = 300, rearPower = 0.7},
      build = {vehicleName = "C", details = {}, tires = {pressureFront = 25}, chassis = {dampingFront = 1.2, brakeBias = 0.6}, body = {balance = 0.55}}})
    t.note(text:gsub("\n", " | "))
    for _, word in ipairs({"turbo", "supercharger", "limiter", "rear", "pressure", "damping"}) do
      t.check("it names the " .. word, text:lower():find(word, 1, true))
    end
    t.check("no grip that was not changed", not text:find("Grip", 1, true))
    text = buildTooltip.get({name = "A", engine = "B", settings = {power = 1}, build = {vehicleName = "C", details = {}, tires = {gripFront = 1.2}}})
    t.check("grip that was changed", text:find("Grip: front 120%, rear 100%", 1, true), text)
  end}
}
