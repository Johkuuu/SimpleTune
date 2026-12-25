-- SimpleTune: something goes wrong inside the mod itself: a page or a pinned gauge that can't be
-- drawn, a part that can't be changed, an engine that can't be read, a build without parts. About a minute.

local buildCode = require("simpleTune/share/buildCode")
local robot = simpleTuneTest.include("carRobot.lua")
local tabErrors = require("simpleTune/ui/tabErrors")
local tabRegistry = require("simpleTune/ui/tabRegistry")
local userSettings = require("simpleTune/userSettings")
local widgets = require("simpleTune/ui/widgets")

local function findTab(id)
  for _, tab in ipairs(tabRegistry.getTabs()) do
    if tab.id == id then return tab end
  end
end

-- Runs action while module[name] raises an error. Returns how often it was called.
local function whileFailing(module, name, action)
  local original, calls = module[name], 0
  module[name] = function() calls = calls + 1 error("made to fail by a test", 0) end
  local ok, err = pcall(action)
  module[name] = original
  if not ok then error(err, 0) end
  return calls
end

-- Counts the messages for the player while action runs.
local function countMessages(action)
  local original, count = ui_message, 0
  rawset(_G, "ui_message", function() count = count + 1 end)
  local ok, err = pcall(action)
  rawset(_G, "ui_message", original)
  if not ok then error(err, 0) end
  return count
end

return {
  {name = "Failures: a page that fails is tried again", run = function(t)
    t.spawn("covet", "15zxi_M")
    t.expectLog("Tab tires failed")
    t.tab("tires")
    local tab = findTab("tires")
    local calls = whileFailing(tab, "draw", function()
      t.sleep(1)
      t.shot("failures page")
    end)
    t.check("it is not drawn on every frame", calls >= 1 and calls <= 2, calls)
    t.wait("it comes back by itself", function() return #t.items("SliderFloat") > 0 end, 10)
    t.shot("failures page again")
  end},
  {name = "Failures: a page that keeps failing stays out until the car is rebuilt", run = function(t)
    local now, original, errorText = 1000, os.time, widgets.errorText
    local calls = 0
    local page = {id = "simpleTuneTestPage", draw = function() calls = calls + 1 error("made to fail by a test", 0) end}
    t.expectLog("Tab simpleTuneTestPage failed")
    rawset(os, "time", function() return now end)
    widgets.errorText = nop
    local ok, err = pcall(function()
      for _ = 1, 600 do -- ten minutes
        tabErrors.draw(page, {})
        now = now + 1
      end
      t.equal("four tries in ten minutes", calls, 4)
      tabErrors.forget()
      tabErrors.draw(page, {})
      t.equal("another one with a rebuilt car", calls, 5)
      -- One that only fails now and then never stays out.
      local tries = 0
      page.draw = function() tries = tries + 1 if tries % 30 == 0 then error("made to fail by a test", 0) end end
      for _ = 1, 1200 do
        tabErrors.draw(page, {})
        now = now + 1
      end
      t.check("a page that works in between goes on", tries > 900, tries)
    end)
    rawset(os, "time", original)
    widgets.errorText = errorText
    tabErrors.forget()
    if not ok then error(err, 0) end
  end},
  {name = "Failures: a pinned gauge that can't be drawn is gone for good", run = function(t)
    t.spawn("covet", "15zxi_M")
    local liveGauges, pins = require("simpleTune/ui/liveGauges"), simpleTune_ui_pinnedGauges
    local key
    for name in pairs(liveGauges.byKey) do
      if not pins.isPinned(name) and (not key or name < key) then key = name end
    end
    if not key then return t.note("the player has pinned every gauge") end
    t.expectLog("Pinned gauge .+ failed")
    pins.toggle(key)
    t.check("it is saved", userSettings.get("pin_" .. key) ~= nil)
    local original = liveGauges.isShown
    liveGauges.isShown = function(gauge, ...)
      if gauge == liveGauges.byKey[key] then error("made to fail by a test", 0) end
      return original(gauge, ...)
    end
    t.frames(3)
    liveGauges.isShown = original
    t.check("it is off the screen", not pins.isPinned(key))
    t.check("and not saved any more", userSettings.get("pin_" .. key) == nil)
    if pins.isPinned(key) then pins.toggle(key) end
    userSettings.set("pin_" .. key, nil) -- also when a check above has failed
  end},
  {name = "Failures: a part that can't be changed", run = function(t)
    t.loadCatalog()
    t.spawn("covet", "15zxi_M")
    t.tab("tires")
    t.expectLog("Could not change the parts") t.expectLog("Could not fit the part")
    local own = robot.readConfig(t)
    local slot, option = {path = "/not_there/", label = "Nowhere"}, {part = "nothing", name = "Nothing"}
    t.equal("a slot that is gone: one message", countMessages(function() simpleTune_tires.fit(slot, option) end), 1)
    t.equal("for engine parts too", countMessages(function() simpleTune_parts.fit(slot, option) end), 1)
    t.sleep(1)
    robot.compareConfigs(t, "the car keeps its parts", own, robot.readConfig(t))
  end},
  {name = "Failures: an engine whose torque curve can't be read", run = function(t)
    t.spawn("covet", "turbo")
    t.expectLog("torqueCurve is switched off for this vehicle %(init%): made to fail by a test")
    local info = t.rebuild("a car without its torque curve", function()
      t.car([[
        require("simpleTune/torqueCurve").init = function() error("made to fail by a test", 0) end
        extensions.unload("simpleTuneVlua")
        extensions.load("simpleTuneVlua")
        simpleTuneVlua.sendInfo()]])
    end)
    if not t.check("it can be tuned", info.stock) then return end
    local ranges = simpleTune_tuner.getRanges()
    t.check("not its power", ranges.power == nil and info.stock.power == nil and info.stock.curve == nil)
    t.check("but its revs, boost and gears", ranges.revLimit and ranges.turboPSI and ranges.gearing and ranges.gear1)
    local limit = math.floor(info.stock.revLimit / 50) * 50 - 500
    local result = t.tune({power = 2, revLimit = limit, turboPSI = ranges.turboPSI.max, gearing = 1.2, indestructible = true, exhaust = "straight"})
    t.check("no output is made up", result.power == nil and result.curve == nil)
    t.equal("the power setting stays at stock", simpleTune_tuner.getSettings().power, 1)
    t.equal("the rev limit works", t.car('return powertrain.getDevice("mainEngine").maxRPM'), limit)
    t.check("the boost too", t.car('return require("simpleTune/turboBoost").getOffset()') > 0)
    t.check("and the protection", t.car('return powertrain.getDevice("mainEngine").maxPhysicalAV == math.huge'))
    t.tab("quickTune")
    t.find("##simpleTuneSliderRev limit") t.find("Stock")
    for _, item in ipairs(t.items()) do
      t.check("nothing for the power on the page", item.label ~= "##simpleTuneSliderPower" and not item.label:find("%%"), item.label)
    end
    t.shot("failures no torque curve")
    for _, page in ipairs(robot.pages) do t.tab(page) end
    t.drive(2)
    t.check("it drives", t.car("return obj:getVelocity():length()") > 1)
    t.rebuild("the same car, readable again", function() core_vehicle_manager.reloadVehicle(0) end)
    t.check("the power can be set again", simpleTune_tuner.getRanges().power)
    robot.resetSliders()
  end},
  {name = "Failures: no code without a build", run = function(t)
    t.expectLog("Could not make a build code: it has no build")
    t.check("a tune from an old version", buildCode.fromSetup({name = "Old", engine = "X", settings = {power = 1.2}}) == nil)
    t.check("a damaged build", buildCode.fromSetup({name = "Old", engine = "X", settings = {}, build = 5}) == nil)
  end}
}
