-- SimpleTune: small things of the window that went wrong once: numbers typed into sliders, a click
-- on Delete that was forgotten, why Load is grey, Esc with an open list, and the window at the
-- end of the screen.
-- About 2 minutes. The player's own saved builds stay as they are.

local im = ui_imgui
local robot = simpleTuneTest.include("carRobot.lua")
local widgets = require("simpleTune/ui/widgets")

local names = {"Edge build", "edge BUILD", "Edge electric"}

local function removeBuilds()
  for _, setup in ipairs(shallowcopy(simpleTune_setups.getAll())) do
    if tableContains(names, setup.name) then simpleTune_setups.remove(setup) end
  end
end

local function findBuild(name)
  for _, setup in ipairs(simpleTune_setups.getAll()) do
    if setup.name == name then return setup end
  end
end

-- Runs action while the Presets page shows no other build than one, so that a click can't
-- reach a build of the player.
local function showOnly(name, action)
  local setups, list = rawget(_G, "simpleTune_setups"), {findBuild(name)}
  local getAll = setups.getAll
  setups.getAll = function() return list end
  local ok, err = pcall(action)
  setups.getAll = getAll
  if not ok then error(err, 0) end
end

local function hasButton(t, label)
  for _, item in ipairs(t.items("Button")) do
    if item.label == label then return true end
  end
  return false
end

-- The tooltip texts that are drawn while action runs.
local function readTooltips(action)
  local original, texts = widgets.showTooltip, {}
  widgets.showTooltip = function(text) table.insert(texts, text) original(text) end
  local ok, err = pcall(action)
  widgets.showTooltip = original
  if not ok then error(err, 0) end
  return texts
end

return {
  {name = "UI edges: a number typed into an alignment slider", run = function(t)
    t.spawn("covet", "15zxi_M")
    t.tab("steering")
    local setting
    for _, candidate in ipairs(simpleTune_steering.getAlignment()) do setting = setting or candidate end
    local label = robot.getWidgets(t, "SliderFloat")[1].label
    local slider, info = robot.reach(t, label), t.state().info
    local target = math.floor((slider.min + (slider.max - slider.min) * 0.75) * 100) / 100
    t.note(string.format("%s: typing %.2f, range %.2f to %.2f", label, target, slider.min, slider.max))
    t.ctrlClick(label)
    t.type(string.format("%.2f", target))
    t.sleep(1)
    t.check("the car waits while the number is typed", t.state().info == info)
    t.rebuild("the number is taken", function() t.key(im.Key_Enter) end)
    t.near("and it is the whole number", t.find(label).value, target, 0.03)
    t.check("a setting has changed", simpleTune_steering.hasAlignmentChanges(), setting and setting.name)
    t.rebuild("stock again", function() simpleTune_steering.resetAlignment() end)
    -- A drag that ends where it began.
    info = t.state().info
    slider = t.find(label)
    local share = (slider.value - slider.min) / (slider.max - slider.min)
    t.drag(label, share, share)
    t.sleep(1)
    t.check("a slider that stays where it was does not rebuild the car", t.state().info == info or simpleTune_steering.hasAlignmentChanges())
  end},
  {name = "UI edges: Tune only, Delete and two names alike", run = function(t)
    t.loadCatalog()
    t.spawn("covet", "turbo")
    removeBuilds()
    t.tune({power = 1.6, gearing = 1.2, launch = true, launchRPM = 4000, exhaust = "straight"})
    local build, engine = simpleTune_builds.getCurrent(), t.state().info.displayName
    simpleTune_setups.save(names[1], engine, {power = 1.2, turboPSI = 5}, build)
    t.tab("presets")
    simpleTune_tuner.setQuickTune({power = 1.2, turboPSI = 5})
    local settings = simpleTune_tuner.getSettings()
    t.near("Tune only takes the power", settings.power, 1.2)
    t.check("and leaves the rest", settings.launch and settings.launchRPM == 4000 and settings.exhaust == "straight" and settings.gearing == 1.2, jsonEncode(settings))
    showOnly(names[1], function()
      t.frames(3)
      t.click("Delete###delete")
      t.check("Delete asks first", findBuild(names[1]) and hasButton(t, "Confirm###delete"))
      t.tab("tires")
      t.tab("presets")
      t.check("the question is forgotten on another page", hasButton(t, "Delete###delete") and not hasButton(t, "Confirm###delete"))
    end)
    -- A list edited by hand can hold two names that differ in capital letters only.
    local twin = deepcopy(findBuild(names[1]))
    twin.name = names[2]
    table.insert(simpleTune_setups.getAll(), twin)
    simpleTune_setups.remove(twin)
    t.check("the one that was meant is deleted", findBuild(names[1]) and not findBuild(names[2]))
    removeBuilds()
  end},
  {name = "UI edges: why Load is grey", run = function(t)
    t.loadCatalog()
    t.spawn("covet", "turbo")
    removeBuilds()
    local build = simpleTune_builds.getCurrent()
    build.isElectric = true
    simpleTune_setups.save(names[3], "Motor", {power = 1}, build)
    t.tab("presets")
    showOnly(names[3], function()
      t.frames(3)
      local item = t.find("Load")
      local texts = readTooltips(function()
        t.mouse((item[1] + item[3]) / 2, (item[2] + item[4]) / 2)
        t.frames(5)
      end)
      t.check("the tooltip says why", texts[1] and texts[1]:find("electric", 1, true), texts[1])
      t.shot("edges grey load")
    end)
    removeBuilds()
  end},
  {name = "UI edges: Esc closes an open list first, then the window", run = function(t)
    t.spawn("covet", "15zxi_M")
    t.tab("tires")
    local function isAnyListOpen()
      for _, item in ipairs(t.items("Selectable1")) do
        if item.combo then return true end
      end
      return false
    end
    local function pressEsc()
      extensions.hook("onSimpleTuneClose")
      t.frames(3)
    end
    local label = t.items("BeginCombo")[1].label
    t.click(label)
    t.check("the list opens", isAnyListOpen(), label)
    pressEsc()
    t.check("Esc closes the list", not isAnyListOpen())
    t.check("and leaves the window open", simpleTune_ui_mainWindow.onSerialize().open)
    t.click(label)
    t.check("the list opens again", isAnyListOpen())
    pressEsc()
    pressEsc()
    t.check("the second Esc closes the window", not simpleTune_ui_mainWindow.onSerialize().open)
  end},
  {name = "UI edges: the window stops growing at the end of the screen", run = function(t)
    t.tab("quickTune")
    local corner, size = {}, {}
    -- The window's place is only known while it is drawn.
    local bounds = require("simpleTune/ui/windowBounds")
    local remember = bounds.remember
    bounds.remember = function()
      local position, extent = im.GetWindowPos(), im.GetWindowSize()
      corner.x, corner.y, size.x, size.y = position.x, position.y, extent.x, extent.y
      remember()
    end
    local ok, err = pcall(function()
      t.frames(3)
      local x, y, width, height = corner.x, corner.y, size.x, size.y
      local viewport = im.GetMainViewport()
      local right = viewport.Pos.x + viewport.Size.x
      t.mouse(x + width - 3, y + height - 3)
      t.mouse(x + width - 3, y + height - 3, true)
      t.mouse(right - 1, y + height - 3)
      t.mouse(right + 30, y + height - 3)
      t.frames(5) -- the window follows the mouse some frames later
      local grown = size.x
      t.frames(40)
      t.near("it stands still with the mouse", size.x, grown, 0.001)
      t.near("and stays at its place", corner.x, x, 0.001)
      t.mouse(x + width - 3, y + height - 3)
      t.mouse(x + width - 3, y + height - 3, false)
      t.frames(5)
      t.near("its size is as before", size.x, width, 0.02)
      t.check("it is inside the screen", corner.x + size.x <= right + 1, corner.x + size.x)
    end)
    bounds.remember = remember
    if not ok then error(err, 0) end
  end}
}
