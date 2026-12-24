-- SimpleTune: a monkey at the mouse and the keyboard. On every car it clicks, drags, types and scrolls
-- at random in the window, while the car is reset, rebuilt, swapped for another or taken away under it.
-- It never waits for the mod. A failed run can be repeated: the same car gets the same random numbers
-- (the frames between two actions still differ). "monkey:covet" runs one car, "monkey" all of them.

local robot = simpleTuneTest.include("carRobot.lua")

local actions = 220 -- per car
local typed = {"v8", "100% %s %d %n", "\195\164\195\182\195\188 \226\130\172", ("x"):rep(300), "\"]]--[[", "../../..", " ", "etk 6", "##", "###id"}

local function getLabel(item) return item.label end

-- Uses one widget the way it is meant to be used.
local function use(t, random, item)
  if item.kind == "SliderFloat" then
    t.drag(getLabel(item), random(), random())
  elseif item.kind == "InputText" then
    t.click(getLabel(item))
    t.type(typed[random(1, #typed)])
  else
    t.click(getLabel(item), random())
  end
end

local function useAny(t, random)
  local list = {}
  for _, item in ipairs(t.items()) do
    if item.isVisible then table.insert(list, item) end
  end
  if #list == 0 then return end
  -- A list that is open covers the page, so something in it is picked.
  local open = {}
  for _, item in ipairs(list) do if item.combo then table.insert(open, item) end end
  if #open > 0 then list = open end
  pcall(use, t, random, list[random(1, #list)]) -- the widget can be gone by now
end

local function disturb(t, random)
  local kind = random(1, 12)
  local vehicleId = be:getPlayerVehicleID(0)
  if kind <= 3 then
    be:resetVehicle(0)
  elseif kind == 4 then
    core_vehicle_manager.reloadVehicle(0)
  elseif kind == 5 then
    simpleTune_ui_mainWindow.onSimpleTuneToggle()
    t.frames(random(1, 5))
    simpleTune_ui_mainWindow.onDeserialized({open = true, tab = robot.pages[random(1, #robot.pages)]})
  elseif kind == 6 then
    local engines = simpleTune_catalog.getEngines()
    simpleTune_swapper.swap(vehicleId, engines[random(1, #engines)])
  elseif kind == 7 then
    local gearboxes = simpleTune_catalog.getGearboxes()
    simpleTune_swapper.swapGearbox(vehicleId, gearboxes[random(1, #gearboxes)])
  elseif kind == 8 then
    simpleTune_swapper.restore(vehicleId)
  elseif kind == 9 then
    simpleTune_swapper.restoreGearbox(vehicleId)
  elseif kind == 10 then
    local setups = simpleTune_setups.getAll()
    if #setups > 0 then
      local setup = setups[random(1, #setups)]
      if setup.build then simpleTune_builds.load(setup.build, setup.settings) end
    end
  else
    simpleTune_ui_mainWindow.onDeserialized({open = true, tab = robot.pages[random(1, #robot.pages)]})
  end
end

local function run(t, model, config)
  local random = robot.newRandom(robot.seedOf(model .. "monkey"))
  t.spawn(model, config)
  t.tab("quickTune")
  for _ = 1, actions do
    if not simpleTune_ui_mainWindow.onSerialize().open then t.tab(robot.pages[random(1, #robot.pages)]) end
    if random() < 0.06 then disturb(t, random) elseif random() < 0.08 and t.pageArea() then t.wheel(t.pageArea(), random(-3, 3)) else useAny(t, random) end
    t.frames(random(1, 20))
  end
  t.releaseMouse()
  if not be:getPlayerVehicle(0) then return end
  local info = robot.settle(t, 1.5)
  t.check("the car answers", t.car("return 1") == 1)
  t.check("the report has no bad number", not robot.findBadNumber(info, "info"), robot.findBadNumber(info, "info"))
  for _, page in ipairs(robot.pages) do t.tab(page) end
  local speed = t.car("return obj:getVelocity():length()")
  t.check("the car is still in one piece", speed == speed and speed < 400, speed)
end

local tests = {{name = "The parts index", run = function(t) t.loadCatalog() end}}
for _, model in ipairs(robot.getModels()) do
  if model.type ~= "Prop" and model.type ~= "Trailer" then
    table.insert(tests, {name = model.type .. ": " .. model.key, run = function(t) run(t, model.key, model.config) end})
  end
end
return tests
