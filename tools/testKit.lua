-- SimpleTune: runs test files inside the running game (GE Lua). Developer tool, never packed.
-- Responsibility: give a test simple commands (spawn a car, tune it, ask the car something,
-- click a widget, take a picture), wait exactly as long as each of them needs, and collect
-- the results for game.ps1, which starts this file ("test") and reads simpleTuneTest.
--
-- A test file returns a list of {name = "...", run = function(t) ... end}. A test fails when
-- a check fails, something takes too long, the game finds a car's physics unstable, SimpleTune logs
-- an error or a warning, or the game switches a car off because of an error in the car's Lua.

local M = {results = {}, done = false}
rawset(_G, "simpleTuneTest", M) -- the car's answers and game.ps1 come in through this

local ffi = require("ffi")
local im = ui_imgui
local t = {} -- what a test gets
local job -- the running job, see core_jobsystem
local current -- the result of the running test
local replies, lastReply = {}, 0
local originals = {} -- ImGui functions replaced while testing
-- widget label -> {left, top, right, bottom, frame, label, kind = the ImGui function, isVisible, combo = the
-- list it is in, and for a slider value, min, max, for a text field value}
local items = {}
local openCombo -- label of the list that is being drawn
local isPageOpen = false -- the page of the window is being drawn
local pageArea -- {left, top, right, bottom} of the page
local pageScroll, pageScrollMax = 0, 0 -- how far down the page is scrolled, and how far it can be
local mouse -- {x, y} while the test holds the mouse, otherwise nil
local clipboard = "" -- the player's own clipboard is left alone
local widgetFunctions = {"Button", "InvisibleButton", "Selectable1", "InputText", "SliderFloat", "BeginCombo", "Checkbox"}
local harmlessLog = "quite slow"
local maxDistance = 300 -- meters from the middle of the map
local testMark = "simpleTuneTest begins: " -- a log line per test, so that trouble in the log can be told to belong to one

local function state() return simpleTune_bridge.getState() end

-- Waiting -----------------------------------------------------------------------------

function t.frames(count)
  for _ = 1, count or 1 do job.sleep(0) end
end

t.sleep = function(seconds) job.sleep(seconds) end

-- Waits until isTrue() returns something true, and returns that.
function t.wait(what, isTrue, seconds)
  local clock = hptimer()
  while true do
    local value = isTrue()
    if value then return value end
    if clock:stop() / 1000 > (seconds or 20) then error("took too long: " .. what, 0) end
    t.frames()
  end
end

-- Checks ------------------------------------------------------------------------------

local function fail(text)
  table.insert(current.failed, text)
end

-- The game notes every car whose physics blew up. It takes such a car away the second time.
local function getUnstableCars()
  local ok, shared = pcall(require, "mcp/shared")
  return ok and shared.instabilityLog or {}
end

-- For a test that makes the physics blow up on purpose. Returns how often they did since the last check.
function t.takeUnstable()
  local count = #getUnstableCars()
  table.clear(getUnstableCars())
  return count
end

local function checkPhysics(what)
  local cars = getUnstableCars()
  if #cars == 0 then return end
  fail(string.format("the physics of %s became unstable %d times before: %s", tostring(cars[1].jbeam), #cars, what))
  table.clear(cars)
end

function t.check(what, isTrue, detail)
  current.checks = current.checks + 1
  checkPhysics(what)
  if not isTrue then fail(what .. (detail ~= nil and " (" .. tostring(detail) .. ")" or "")) end
  return isTrue
end

function t.equal(what, value, expected)
  return t.check(what, value == expected, "got " .. tostring(value) .. ", expected " .. tostring(expected))
end

-- tolerance: a share of the expected value, 0.01 = 1 %.
function t.near(what, value, expected, tolerance)
  local isNear = type(value) == "number" and type(expected) == "number"
    and math.abs(value - expected) <= math.abs(expected) * (tolerance or 0.01) + 1e-9
  return t.check(what, isNear, "got " .. tostring(value) .. ", expected about " .. tostring(expected))
end

function t.note(text) table.insert(current.notes, tostring(text)) end

-- For a test that makes the mod log something on purpose: a Lua pattern of lines to accept.
function t.expectLog(pattern) table.insert(M.expected, pattern) end

-- The car -----------------------------------------------------------------------------

t.state = state

-- Runs action, which makes the game rebuild or replace the car, and waits until the new car
-- has reported its engine and its output. Returns its info (see simpleTune/bridge.lua).
function t.rebuild(what, action)
  local old = state().info
  action()
  t.wait(what .. ": the car's report", function() return state().info and state().info ~= old end, 60)
  local info = state().info
  -- A spawn can attach twice, so the car counts as ready once the same report has stood for a moment.
  local clock = hptimer()
  while clock:stop() / 1000 < 0.4 do
    t.frames()
    if state().info ~= info then info, clock = state().info, hptimer() end
  end
  t.wait(what .. ": the car's report", function() return state().info end)
  if state().info.stock then t.wait(what .. ": the engine's output", function() return state().result end) end
  return state().info
end

-- A new car appears where the last one was. After hours of driving that can be past the edge of
-- the map, where it falls forever. Without a car it appears where the camera is, which can be worse.
-- Returns the place for that case.
local function returnToStart()
  local vehicle, start = getPlayerVehicle(0), scenetree.findObject("spawn_default")
  if not start then return end
  local place = start:getPosition()
  if not vehicle then return place end
  if vehicle:getPosition():distance(place) > maxDistance then spawn.safeTeleport(vehicle, place, quat(0, 0, 0, 1)) end
end

-- config: the name of a .pc file of the model, without the ending.
function t.spawn(model, config)
  local place = returnToStart()
  return t.rebuild(model .. " " .. config, function()
    core_vehicles.replaceVehicle(model, {config = "vehicles/" .. model .. "/" .. config .. ".pc", pos = place})
  end)
end

-- Waits for the index of all engines and parts, which is read when a page needs it.
function t.loadCatalog()
  t.tab("engine")
  t.wait("the parts index", function() return simpleTune_catalog.getStatus() == "ready" end, 90)
end

-- A strong engine of the game to swap in, the same one on every run.
function t.pickEngine()
  t.loadCatalog()
  local picked
  for _, engine in ipairs(simpleTune_catalog.getEngines()) do
    if not engine.mod and not engine.isDuplicate and engine.fuel == "gasoline" and (engine.powerKW or 0) > 250
      and (not picked or engine.id < picked.id) then
      picked = engine
    end
  end
  return picked
end

-- Changes slider settings of the Quick Tune page and waits for the new output, which it returns.
function t.tune(settings)
  local old = state().result
  if settings then simpleTune_tuner.change(settings) else simpleTune_tuner.resetEngine() end
  t.wait("the output after a tune", function() return state().result and state().result ~= old end, 10)
  return state().result
end

-- Runs code in the car's Lua and returns its value (a number, text or plain table).
function t.car(code)
  lastReply = lastReply + 1
  local id, vehicle = lastReply, getPlayerVehicle(0)
  if not vehicle then error("the car is gone", 0) end
  vehicle:queueLuaCommand(string.format([[
    local run, ok, value = loadstring(%q)
    if run then ok, value = pcall(run) else ok, value = false, "the code can't be read" end
    if not ok then value = tostring(value) end
    obj:queueGameEngineLua(string.format("simpleTuneTest.reply(%d, %%s, %%s)", tostring(ok), serialize({value})))]], code, id))
  local reply = t.wait("the car's answer", function() return replies[id] end, 10)
  replies[id] = nil
  if not reply.ok then error("in the car: " .. tostring(reply.value), 0) end
  return reply.value
end

-- Drives forward at full throttle and brakes again. The car shifts by itself, and traction
-- control is off where the car has a drive mode for that.
function t.drive(seconds)
  t.car([[input.event("parkingbrake", 0, 2)
    pcall(controller.mainController.setGearboxMode, "arcade")
    pcall(function() controller.getController("driveModes").setDriveMode("off") end)
    input.event("throttle", 1, 2)]])
  t.sleep(seconds)
  t.car([[input.event("throttle", 0, 2) input.event("brake", 1, 2)]])
end

function M.reply(id, ok, values) replies[id] = {ok = ok, value = values[1]} end

-- The window --------------------------------------------------------------------------

-- Opens the window on a page. It is drawn at least twice before this returns.
function t.tab(id)
  simpleTune_ui_mainWindow.onDeserialized({open = true, tab = id})
  t.frames(3)
  t.equal("the page on show", simpleTune_ui_mainWindow.onSerialize().tab, id)
end

function t.closeWindow()
  if simpleTune_ui_mainWindow.onSerialize().open then simpleTune_ui_mainWindow.onSimpleTuneToggle() end
end

-- Asks game.ps1 for a picture of the game's window.
function t.shot(name)
  t.frames(2)
  M.shot = name
  t.wait("the picture " .. name, function() return not M.shot end, 20)
end

local frame = 0

local function replace(name, new)
  originals[name] = originals[name] or im[name]
  im[name] = new(originals[name])
end

local function watchWidgets()
  for _, name in ipairs(widgetFunctions) do
    if im[name] then
      replace(name, function(original)
        return function(label, ...)
          local a, b, c = original(label, ...)
          if type(label) == "string" then
            local from, to = im.GetItemRectMin(), im.GetItemRectMax()
            local item = {from.x, from.y, to.x, to.y, frame, label = label, kind = name, isVisible = im.IsItemVisible(), combo = openCombo, isOnPage = isPageOpen}
            if name == "SliderFloat" then
              local value, min, max = ...
              item.value, item.min, item.max = value[0], min, max
            elseif name == "InputText" then
              item.value = ffi.string((...))
            elseif name == "BeginCombo" and a then
              openCombo = label
            end
            items[label] = item
          end
          return a, b, c
        end
      end)
    end
  end
  replace("BeginChild1", function(original)
    return function(name, ...)
      local isShown = original(name, ...)
      if name:find("^simpleTuneTab") then -- every page has its own
        isPageOpen = true
        local position, size = im.GetWindowPos(), im.GetWindowSize()
        pageArea = {position.x, position.y, position.x + size.x, position.y + size.y}
        pageScroll, pageScrollMax = im.GetScrollY(), im.GetScrollMaxY()
      end
      return isShown
    end
  end)
  replace("EndChild", function(original) return function() isPageOpen = false original() end end)
  replace("EndCombo", function(original) return function() openCombo = nil original() end end)
  replace("SetClipboardText", function() return function(text) clipboard = text end end)
  replace("GetClipboardText", function() return function() return clipboard end end)
end

-- Where a widget is, by its label, or by the part of the label before "##".
function t.find(label)
  return t.wait("the widget " .. label, function()
    for name, item in pairs(items) do
      if item[5] >= frame - 1 and (name == label or name:match("^(.-)##") == label) then return item end
    end
  end, 3)
end

-- Every widget that was drawn on the last frame, from top to bottom. kind: the ImGui function, nil for all.
function t.items(kind)
  local list = {}
  for _, item in pairs(items) do
    if item[5] >= frame - 1 and (not kind or item.kind == kind) then table.insert(list, item) end
  end
  table.sort(list, function(a, b)
    if a[2] ~= b[2] then return a[2] < b[2] end
    if a[1] ~= b[1] then return a[1] < b[1] end
    return a.label < b.label
  end)
  return list
end

local function moveTo(item, share)
  mouse = mouse or {}
  mouse.x, mouse.y = item[1] + (item[3] - item[1]) * share, (item[2] + item[4]) / 2
  t.frames(2)
end

local function press(isDown)
  im.ImGuiIO_AddMouseButtonEvent(im.GetIO(), 0, isDown)
  t.frames(2)
end

-- A real click, as ImGui sees it. The game needs no focus. share: 0 is the left end, 1 the right end.
function t.click(label, share)
  moveTo(t.find(label), share or 0.5)
  press(true)
  press(false)
  t.frames() -- what the click changes is drawn on the next frame
end

-- Presses at one place of a widget and lets go at another, for sliders.
function t.drag(label, from, to)
  local item = t.find(label)
  moveTo(item, from)
  press(true)
  for step = 1, 5 do moveTo(item, from + (to - from) * step / 5) end
  press(false)
end

-- Turns the mouse wheel over a widget: below 0 is down the page.
function t.scroll(label, notches)
  moveTo(t.find(label), 0.5)
  im.ImGuiIO_AddMouseWheelEvent(im.GetIO(), 0, notches)
  t.frames(10)
end

-- Where the page is on the screen: {left, top, right, bottom}.
function t.pageArea() return pageArea end

-- How far down the page is scrolled, and how far down it can be, in pixels.
function t.pageScroll() return pageScroll, pageScrollMax end

-- Gives the SimpleTune window a size, at the normal UI scale. 1, 1 is the smallest one it takes.
function t.windowSize(width, height)
  local scale = require("simpleTune/ui/theme").scale()
  im.SetWindowSize2("SimpleTune###simpleTuneWindow", im.ImVec2(width * scale, height * scale), im.Cond_Always)
  t.frames(4)
end

-- Turns the wheel once in the middle of an area. For a moment ImGui gives every turn to the window that
-- got the last one, also when another page is on show by then, until the mouse has moved.
function t.wheel(area, notches)
  mouse = mouse or {}
  mouse.x, mouse.y = area[1] + 1, area[2] + 1
  t.frames(2)
  mouse.x, mouse.y = area[1] + (area[3] - area[1]) * 0.985, (area[2] + area[4]) / 2
  t.frames(1)
  im.ImGuiIO_AddMouseWheelEvent(im.GetIO(), 0, notches)
  t.frames(3)
end

-- Types into the text field that was clicked last.
function t.type(text)
  im.ImGuiIO_AddInputCharactersUTF8(im.GetIO(), text)
  t.frames(3)
end

-- Empties a text field and leaves the cursor in it.
function t.clear(label)
  t.sleep(0.5) -- ImGui drops what is typed while the game's window is put away after a picture
  t.click(label)
  t.key(im.Key_End)
  for _ = 1, #t.find(label).value do t.key(im.Key_Backspace) end
  t.equal("the field " .. label .. " is empty", t.find(label).value, "")
end

-- Presses a key of ImGui and lets it go, for example im.Key_Enter.
function t.key(key)
  for _, isDown in ipairs({true, false}) do
    im.ImGuiIO_AddKeyEvent(im.GetIO(), key, isDown)
    t.frames(3)
  end
end

-- A click with Ctrl held down, which turns a slider into a text field. The game sets Ctrl to what
-- the real keyboard says on every frame, so it goes down in the very frame of the click.
function t.ctrlClick(label)
  moveTo(t.find(label), 0.5)
  im.ImGuiIO_AddKeyEvent(im.GetIO(), im.Mod_Ctrl, true)
  press(true)
  press(false)
end

-- Holds the mouse button down at any place of the screen or lets it go there, for the window itself.
function t.mouse(x, y, isDown)
  mouse = mouse or {}
  mouse.x, mouse.y = x, y
  t.frames(2)
  if isDown ~= nil then press(isDown) end
end

-- What the mod reads when a build code is pasted, and where it puts one that is copied.
function t.setClipboard(text) clipboard = text end
function t.getClipboard() return clipboard end

-- A helper file in the folder of this one, for example "carRobot.lua". Returns what the file returns.
-- For the top of a test file: simpleTuneTest.include.
function M.include(name)
  local path = M.folder .. name
  return assert(loadstring(readFile(path) or "error('no such file: " .. name .. "')", "@" .. path))()
end

-- Takes the mouse off every widget.
function t.releaseMouse()
  mouse = nil
  im.ImGuiIO_AddMousePosEvent(im.GetIO(), -1e30, -1e30)
  t.frames(2)
end

-- Runs while a test runs, on every frame before the window is drawn or after it.
local function holdMouse()
  while not M.done do
    frame = frame + 1
    if mouse then im.ImGuiIO_AddMousePosEvent(im.GetIO(), mouse.x, mouse.y) end
    coroutine.yield()
  end
end

-- The state for game.ps1, as JSON. An empty list is left out: JSON can't tell it from an empty object.
function M.report()
  local results = {}
  for i, result in ipairs(M.results) do
    results[i] = {name = result.name, checks = result.checks, seconds = result.seconds,
      failed = result.failed[1] and result.failed, notes = result.notes[1] and result.notes}
  end
  return jsonEncode({done = M.done, shot = M.shot, running = M.running, results = results[1] and results,
    log = M.log and M.log[1] and M.log})
end

-- Running -----------------------------------------------------------------------------

local logSeconds, logTest = 0, "" -- the time of the last line that was read, and the test it belongs to

local function readLog()
  local ok, text = pcall(require("mcp/shared").readLogFrom, 0)
  return ok and text or ""
end

local function isExpected(line)
  if line:find(harmlessLog, 1, true) then return true end
  for _, pattern in ipairs(M.expected) do
    if line:find(pattern) then return true end
  end
  return false
end

-- True for an error or a warning of the mod, and when the game has switched a car off after an error.
local function isTrouble(line)
  if line:find("DISABLING VEHICLE", 1, true) then return true end
  return (line:find("|E|", 1, true) or line:find("|W|", 1, true)) and line:lower():find("simpletune", 1, true)
end

-- Adds the trouble in the log since the last call to M.log. Every line begins with the seconds
-- since the game was started, and that is what tells new lines from old ones: the game throws
-- away the oldest quarter of a long log, so a place in the file means nothing later on.
local function collectLogTrouble()
  local newest = logSeconds
  for line in readLog():gmatch("([^\r\n]+)[\r\n]") do -- the last line may not be whole yet
    local seconds = tonumber(line:match("^%s*(%d+%.%d+)|"))
    if seconds and seconds > logSeconds then
      newest = math.max(newest, seconds)
      logTest = line:match(testMark .. "(.*)") or logTest
      if isTrouble(line) and not isExpected(line) then table.insert(M.log, "[" .. logTest .. "] " .. line:sub(1, 300)) end
    end
  end
  logSeconds = newest
end

local function runTest(test)
  current = {name = test.name, checks = 0, failed = {}, notes = {}}
  M.running = test.name
  log("I", "test", testMark .. test.name)
  table.clear(getUnstableCars())
  local clock = hptimer()
  local ok, err = xpcall(function() test.run(t) end, function(message) return tostring(message) end)
  checkPhysics("the end of the test")
  if not ok then fail(tostring(err)) end
  pcall(t.releaseMouse)
  current.seconds = clock:stop() / 1000
  table.insert(M.results, current)
  collectLogTrouble() -- after every test: a long run writes more than the log can hold
end

-- files: {path inside the user folder, filter = only the tests with this text in their name}.
function M.start(files)
  M.expected, M.log = {}, {}
  M.folder = files[1].path:match("^(.*/)tests/")
  extensions.core_jobsystem.create(holdMouse, 1)
  extensions.core_jobsystem.create(function(newJob)
    job = newJob
    collectLogTrouble()
    table.clear(M.log) -- what was there before the run
    watchWidgets()
    for _, file in ipairs(files) do
      local path = file.path
      local chunk, err = loadstring(readFile(path) or "error('no such file')", "@" .. path)
      local ok, tests = pcall(chunk or function() error(err, 0) end)
      if not ok then
        local message = tests
        tests = {{name = path .. " " .. file.filter, run = function() error(message, 0) end}}
      end
      for _, test in ipairs(tests) do
        if test.name:find(file.filter, 1, true) then runTest(test) end
      end
    end
    for name, original in pairs(originals) do im[name] = original end
    job.sleep(1.5) -- the game writes its log with a delay
    collectLogTrouble()
    M.done = true
  end, 1)
end

return M
