-- SimpleTune: build codes, car configs and settings that are wrong on purpose. The car must stay
-- drivable and nothing may be read as something else. About 3 minutes. See badFiles.lua as well.

local buildCode = require("simpleTune/share/buildCode")
local mime = require("mime")
local robot = simpleTuneTest.include("carRobot.lua")
local sortedJson = require("simpleTune/share/sortedJson")
local textCodec = require("simpleTune/share/textCodec")

-- Made by a fuzzer: 120 slots inside each other, more than any build has.
local deepCode = "ST1-AC8cLMhmI+88NIg8UwLCpVOInGTBapDy4pIa7zQLyipviv7FHSjbNDo+AO2BGpk5qbJiypA"

local nan, inf = 0 / 0, math.huge

-- Any text as a code whose length and checksum are right.
local function makeCode(text)
  local packed, sum = textCodec.pack(text), 1
  for i = 1, #text do sum = (sum * 31 + text:byte(i)) % 4294967291 end
  local bytes = string.char(math.floor(#packed / 256), #packed % 256)
  for i = 3, 0, -1 do bytes = bytes .. string.char(math.floor(sum / 256 ^ i) % 256) end
  return "ST1-" .. mime.b64(bytes .. packed):gsub("=", "")
end

local function checkCar(t, what)
  robot.settle(t, 0.5)
  t.check(what .. ": the car has an engine", t.state().info and t.state().info.hasEngine)
  t.check(what .. ": it can still be rebuilt", pcall(t.rebuild, what, function() core_vehicle_manager.reloadVehicle(0) end))
  t.check(what .. ": it stands on its wheels", t.car("return obj:getVelocity():length()") < 30)
end

-- Pastes the code, and loads what comes out of it.
local function tryCode(t, what, code)
  local setup, problem = buildCode.toSetup(code)
  if not setup then return t.check(what .. ": refused with a reason", type(problem) == "string", problem) end
  local message = simpleTune_builds.load(setup.build, setup.settings)
  t.note(what .. ": taken, " .. tostring(message))
  checkCar(t, what)
  return setup
end

local function newSetup(build, settings) return jsonEncode({name = "Bad", engine = "X", settings = settings or {}, build = build}) end

local function chain(depth)
  local parts, path = {}, "/"
  for i = 1, depth do path = path .. "s" .. i .. "/" parts[path] = "p" .. i end
  return parts
end

return {
  {name = "Bad data: build codes that want to break the car", run = function(t)
    t.loadCatalog()
    t.spawn("covet", "15zxi_M")
    t.expectLog("Left %d+ values out") t.expectLog("Could not read a build code") t.expectLog("could not be fitted") t.expectLog("Ignoring") t.expectLog("Could not swap to")
    local ownConfig = robot.readConfig(t)
    tryCode(t, "120 slots deep", deepCode)
    robot.compareConfigs(t, "and changes nothing", ownConfig, robot.readConfig(t))
    tryCode(t, "10000 lists inside each other", makeCode(("["):rep(10000) .. ("]"):rep(10000)))
    tryCode(t, "3000 builds inside each other, never closed", makeCode(('{"build":'):rep(3000)))
    tryCode(t, "3000 slots", makeCode(newSetup({model = "covet", carParts = chain(300)})))
    tryCode(t, "empty main part", makeCode(newSetup({model = "covet", carParts = {["/"] = "", ["/covet_body/"] = "", ["/covet_frame/"] = ""}})))
    tryCode(t, "a part of another slot", makeCode(newSetup({model = "covet", carParts = {["/covet_body/"] = "covet_wheel_01a"}})))
    tryCode(t, "paths to elsewhere", makeCode(newSetup({model = "covet", engine = {folder = "../../..", part = "x"}, gearbox = {folder = "..", part = "/"}, kits = {turbocharger = {folder = "a/b", part = "c"}}})))
    tryCode(t, "an engine made of numbers", makeCode('{"name":"x","engine":5,"settings":{"power":"2"},"build":{"model":"covet","engine":{"folder":1,"part":{}}}}'))
    tryCode(t, "huge numbers", makeCode('{"name":"x","settings":{"power":1e5,"revLimit":-9e5,"gear1":1e6,"turboPSI":999999},"build":{"model":"covet","chassis":{"heightFront":1e6,"brakeForce":-5},"tires":{"gripFront":1e6,"pressureFront":-1e6},"body":{"weight":0},"alignment":{"$camber_FL":1e6}}}'))
    tryCode(t, "names with formats", makeCode('{"name":"%s%n%d ##x","engine":"%s","settings":{},"build":{"model":"covet","vehicleName":"%s%s"}}'))
    tryCode(t, "no car of this game", makeCode(newSetup({model = "../covet"})))
    tryCode(t, "another car's engine that is not there", makeCode(newSetup({model = "etk800", ownEngine = {folder = "etk800", part = "not_there"}})))
    robot.resetSliders()
  end},
  {name = "Bad data: tables inside each other never reach the reader", run = function(t)
    local function nest(depth, open, close) return open:rep(depth) .. close:rep(depth) end
    local build = sortedJson.encode({name = 'A "name" with [[[ {{{ \\ // /* and \n', settings = {power = 1.5e-7, indestructible = true}, build = {model = "covet"}})
    t.check("a build is let through", sortedJson.isOwn(build, 3), build)
    t.equal("and read as it was", (jsonDecode(build) or {}).name, 'A "name" with [[[ {{{ \\ // /* and \n')
    t.check("but not with more tables than allowed", not sortedJson.isOwn(build, 2))
    t.check("20 lists", sortedJson.isOwn(nest(20, "[", "]"), 20) and not sortedJson.isOwn(nest(21, "[", "]"), 20))
    local deep = nest(200, "[", "]")
    for what, text in pairs({
      ["200 lists"] = deep, ["200 tables"] = nest(200, '{"a":', "}"), ["never closed"] = ("["):rep(200),
      ["behind an escaped quote mark"] = '["\\"",' .. deep .. ',"\\""]', ["behind an escaped backslash"] = '["\\\\",' .. deep .. ',"\\\\"]',
      ["between comments"] = '[/*"*/' .. deep .. '/*"*/]', ["behind a line comment"] = '[//"\n' .. deep .. '//"\n]',
      ["between other quote marks"] = "['\"'," .. deep .. ",'\"']", ["behind half a text"] = '["a,' .. deep .. ']'
    }) do
      t.check(what .. ": not let through", not sortedJson.isOwn(text, 100))
      t.check(what .. ": refused as a code", buildCode.toSetup(makeCode(text)) == nil)
    end
    -- Only so that a game update which changes it is noticed: the check above doesn't count on it.
    local function canRead(depth)
      local ok, data = pcall(jsonDecode, nest(depth, "[", "]"))
      return ok and type(data) == "table"
    end
    t.note(string.format("the game's own reader: 100 lists %s, 101 lists %s", canRead(100) and "read" or "refused", canRead(101) and "read" or "refused"))
  end},
  {name = "Bad data: damaged build codes", run = function(t)
    t.expectLog("Could not read a build code") t.expectLog("Left %d+ values out")
    local random = robot.newRandom(41)
    local good = makeCode(newSetup({model = "covet", carParts = chain(10)}, {power = 1.5}))
    t.check("the good one is read", buildCode.toSetup(good))
    local taken = 0
    for i = 1, 150 do
      local at = random(5, #good)
      local code
      if i % 3 == 0 then code = good:sub(1, at) elseif i % 3 == 1 then code = good:sub(1, at - 1) .. string.char(random(1, 255)) .. good:sub(at + 1) else code = good:sub(1, at) .. good:sub(at + random(2, 9)) end
      local ok, setup = pcall(buildCode.toSetup, code)
      t.check("no error from a damaged code", ok, setup)
      if ok and setup and jsonEncode(setup) ~= jsonEncode((buildCode.toSetup(good))) then taken = taken + 1 end
      if i % 10 == 0 then t.frames() end
    end
    t.equal("none is read as something else", taken, 0)
    local clock = hptimer()
    for _, text in ipairs({"", "ST1-", ("ST1-"):rep(20000), ("A"):rep(250000), "ST1-" .. ("/"):rep(200000), ("x"):rep(5e6), "ST99-abc", "ST" .. ("9"):rep(5000) .. "-", "\0\1\2ST1-\0"}) do
      t.check("junk is refused", pcall(buildCode.toSetup, text) and not buildCode.toSetup(text))
    end
    local seconds = clock:stop() / 1000
    t.check("quickly", seconds < 6, seconds)
    t.note(string.format("junk read in %.2f s", seconds))
  end},
  {name = "Bad data: a car config with nonsense in the mod's entry", run = function(t)
    t.loadCatalog()
    t.expectLog("Ignoring") t.expectLog("Could not swap to") t.expectLog("Could not fit") t.expectLog("Could not match")
    local loop = {} loop.path, loop.children = "/", {a = {path = 5}, b = "x", [3] = {}}
    local entries = {
      ["a text"] = "nonsense", ["numbers"] = {engine = 1, gearbox = 2, kits = 3, originalParts = 4, originalAlignment = 5},
      ["empty tables"] = {engine = {}, gearbox = {}, kits = {turbocharger = {}, supercharger = {}, other = {}}, originalParts = {{}, {}}, originalAlignment = {{}}},
      ["paths to elsewhere"] = {engine = {id = "x", folder = "../..", part = "x"}, gearbox = {id = "x", folder = "a/b", part = "x"}, kits = {turbocharger = {folder = "", part = ""}}},
      ["parts that are not there"] = {engine = {id = "covet/x", folder = "covet", part = "x"}, gearbox = {id = "covet/x", folder = "covet", part = "x"}, kits = {supercharger = {folder = "covet", part = "x"}}},
      ["parts that are something else"] = {engine = {id = "covet/covet_body", folder = "covet", part = "covet_body"}, gearbox = {id = "covet/covet_body", folder = "covet", part = "covet_body"}, kits = {turbocharger = {folder = "covet", part = "covet_body"}}},
      ["strange originals"] = {originalParts = {["/"] = loop, ["/covet_body/"] = {path = "/", children = 7}}, originalAlignment = {["$x"] = inf, ["$camber_FL"] = "a"}}
    }
    for what, entry in pairs(entries) do
      local ok, err = pcall(t.rebuild, what, function()
        core_vehicles.replaceVehicle("covet", {config = {partConfigFilename = "vehicles/covet/15zxi_M.pc", parts = {}, vars = {}, simpleTune = entry}})
      end)
      if t.check(what .. ": the car comes", ok, err) then
        checkCar(t, what)
        for _, page in ipairs(robot.pages) do t.tab(page) end
      end
    end
    t.shot("bad config")
  end},
  {name = "Bad data: nonsense as settings", run = function(t)
    t.spawn("covet", "turbo")
    t.sleep(1)
    local stock = robot.readCar(t)
    local values = {nan, inf, -inf, -1, 0, 1e300, "2", "x", {}, true}
    local tuners = {simpleTune_tuner, simpleTune_tireTuner, simpleTune_chassisTuner, simpleTune_bodyTuner}
    for i, value in ipairs(values) do
      for _, tuner in ipairs(tuners) do
        local settings = {[value ~= value and "x" or value] = value}
        for name in pairs(tuner.getRanges()) do settings[name] = value end
        settings.exhaust, settings.indestructible, settings.launch = value, value, value
        t.check("no error for value " .. i, pcall(tuner.setAll, settings))
        for name, range in pairs(tuner.getRanges()) do
          local now = tuner.getSettings()[name]
          t.check("value " .. i .. " for " .. name .. " is limited", now == nil or type(now) == "number" and now >= range.min and now <= range.max, now)
        end
      end
      t.sleep(0.4)
      t.check("the car lives with value " .. i, t.car("return obj:getVelocity():length()") < 60)
    end
    robot.resetSliders()
    be:resetVehicle(0)
    t.sleep(3)
    robot.compareCars(t, "and is stock again", stock, robot.readCar(t))
  end}
}
