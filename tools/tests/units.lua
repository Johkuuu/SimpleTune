-- SimpleTune: every page in several sets of units. Reads each text the window draws and finds
-- the ones that name a unit of another set. The player's own units are put back at the end.

local im = ui_imgui
local userSettings = require("simpleTune/userSettings")

local sets = {
  {name = "metric", pressure = "bar", power = "hp", torque = "metric", weight = "kg", temperature = "c", length = "metric",
    labels = {"bar", "hp", "Nm", "kg", "°C", "cm", "km/h"}},
  {name = "imperial", pressure = "psi", power = "bhp", torque = "imperial", weight = "lb", temperature = "f", length = "imperial",
    labels = {"psi", "bhp", "lb-ft", "lb", "°F", "in", "mph"}},
  {name = "others", pressure = "kPa", power = "kw", torque = "metric", weight = "kg", temperature = "k", length = "metric",
    labels = {"kPa", "kW", "Nm", "kg", "K", "cm", "km/h"}},
  {name = "inches of mercury", pressure = "inHg", power = "kw", torque = "imperial", weight = "lb", temperature = "k", length = "imperial",
    labels = {"inHg", "kW", "lb-ft", "lb", "K", "in", "mph"}}
}
local labels = {"psi", "bar", "kPa", "inHg", "hp", "bhp", "kW", "Nm", "lb-ft", "kg", "lb", "°C", "°F", "K", "cm", "in", "m", "km/h", "mph"}
local gameSettings = {pressure = "uiUnitPressure", power = "uiUnitPower", torque = "uiUnitTorque", weight = "uiUnitWeight",
  temperature = "uiUnitTemperature", length = "uiUnitLength"}
local pages = {"parts", "quickTune", "launch", "dyno", "drivetrain", "gearbox", "tires", "suspension", "steering", "body", "liveData", "presets", "engine"}
local drawers = {"TextUnformatted", "ImDrawList_AddText1", "Button", "Selectable1", "BeginCombo"}

-- Returns the unit a text names that does not belong to the set, nil if there is none.
local function findWrong(text, set)
  for _, label in ipairs(labels) do
    local pattern = label:gsub("%-", "%%-")
    local isNamed = text == label or text:find("%d ?" .. pattern .. "%f[^%w%-/]") or text:find("^%a+, " .. pattern .. "$")
    if isNamed and not tableContains(set.labels, label) then return label end
  end
end

local seen -- text -> true while the texts are collected

local function watchTexts()
  local originals = {}
  for _, name in ipairs(drawers) do
    local original = im[name]
    originals[name] = original
    im[name] = function(a, b, c, d, ...)
      if seen then
        if type(a) == "string" then seen[a] = true end
        if type(b) == "string" then seen[b] = true end
        if type(d) == "string" then seen[d] = true end
      end
      return original(a, b, c, d, ...)
    end
  end
  return function()
    seen = nil
    for name, original in pairs(originals) do im[name] = original end
  end
end

local function readPage(t, page, set)
  for kind in pairs(gameSettings) do simpleTune_units.setChoice(kind, set[kind]) end
  t.frames(2)
  seen = {}
  t.frames(3)
  local texts, count = seen, 0
  seen = nil
  for text in pairs(texts) do
    local wrong = findWrong(text, set)
    if wrong then t.check(string.format("%s page, %s: '%s'", page, set.name, text:gsub("\n", " / "):sub(1, 120)), false, wrong) end
    count = count + 1
  end
  t.check(page .. " page: it has texts", count > 5, count)
  return count
end

-- Every text in an info table, with its values filled in.
local function readInfo(t, info, path, set)
  if type(info) == "table" then
    for key, child in pairs(info) do readInfo(t, child, path .. "." .. tostring(key), set) end
  elseif type(info) == "string" and not path:find("settings.units", 1, true) then -- that one explains the units
    local text = simpleTune_units.fillIn(info)
    t.check(path .. " is filled in", not text:find("[{}]"), text)
    t.check(path .. ", " .. set.name, not findWrong(text, set), text)
  end
end

-- Runs a test and puts the units back, also when it fails.
local function withUnits(run)
  return function(t)
    local saved, game = {}, {}
    for kind, setting in pairs(gameSettings) do
      saved[kind], game[setting] = userSettings.get("unit_" .. kind), settings.getValue(setting)
    end
    local ok, err = pcall(run, t)
    settings.setState(game)
    for kind in pairs(gameSettings) do userSettings.set("unit_" .. kind, saved[kind]) end
    simpleTune_units.onSettingsChanged()
    if not ok then error(err, 0) end
  end
end

local function checkPages(t, what, onlyPages)
  local stopWatching = watchTexts()
  local ok, err = pcall(function()
    local count = 0
    for _, page in ipairs(onlyPages or pages) do
      if page ~= "engine" and page ~= "parts" or t.state().info.deviceType ~= "electricMotor" then
        t.tab(page)
        for _, set in ipairs(sets) do count = count + readPage(t, page, set) end
      end
    end
    t.note(what .. ": " .. count .. " texts read")
  end)
  stopWatching()
  if not ok then error(err, 0) end
end

return {
  {name = "Units: every page of a tuned turbo car", run = withUnits(function(t)
    t.spawn("covet", "turbo")
    t.loadCatalog()
    simpleTune_bodyTuner.change({downforceFront = 50, downforceRear = 60})
    simpleTune_chassisTuner.change({heightFront = -0.03, heightRear = 0.02})
    t.tune({power = 1.8})
    checkPages(t, "covet")
    simpleTune_bodyTuner.reset()
    simpleTune_chassisTuner.reset()
    t.tune(nil)
  end)},
  {name = "Units: every page of an electric car", run = withUnits(function(t)
    t.spawn("vivace", "vivace_E")
    checkPages(t, "vivace")
  end)},
  {name = "Units: an axle that is moved in metres", run = withUnits(function(t)
    local display = require("simpleTune/ui/alignmentDisplay")
    t.spawn("hopper", "drag")
    checkPages(t, "hopper", {"steering", "suspension"})
    local function getTrackBar()
      for _, setting in ipairs(simpleTune_steering.getAlignment()) do
        if setting.name == "$trackbar_R2" then return setting end
      end
      error("the car has no rear track bar setting")
    end
    simpleTune_units.setChoice("length", "imperial")
    local setting = getTrackBar()
    local shown, minimum, _, format = display.get(setting, setting.value)
    t.equal("the stock value in inches", simpleTune_units.format(format, shown), "-0.39 in")
    t.near("the left end in inches", minimum, -1.181, 0.001)
    t.equal("back to stock", display.fromShown(setting, -0.3912), setting.stock)
    simpleTune_units.setChoice("length", "metric")
    t.tab("steering")
    t.rebuild("a drag of the track bar", function() t.drag("##simpleTuneSliderRear track bar##$trackbar_R2", 0.5, 0.2) end)
    local value = getTrackBar().value
    t.near("it moved to about the place of the mouse", value, -0.022, 0.15)
    t.near("it stops at whole millimetres", value * 1000, math.floor(value * 1000 + 0.5), 1e-6)
    t.equal("what it shows", simpleTune_units.format(select(4, display.get(setting, value)), value * 100), string.format("%.1f cm", value * 100))
    t.releaseMouse()
    t.shot("track bar in cm")
    t.rebuild("back to stock", function() t.click("Stock alignment") end)
    t.near("the stock value is back", getTrackBar().value, setting.stock, 1e-9)
  end)},
  {name = "Units: the info cards", run = withUnits(function(t)
    for _, set in ipairs(sets) do
      for kind in pairs(gameSettings) do simpleTune_units.setChoice(kind, set[kind]) end
      readInfo(t, require("simpleTune/ui/infoTexts"), "infoTexts", set)
      readInfo(t, require("simpleTune/ui/partInfo"), "partInfo", set)
    end
    simpleTune_units.setChoice("length", "imperial")
    t.equal("a length", simpleTune_units.fillIn("about {length:0.02} lower, {speed:44.44}, 250 %"), "about 0.8 in lower, 99 mph, 250 %")
  end)},
  {name = "Units: the game's own options", run = withUnits(function(t)
    local units = simpleTune_units
    for kind in pairs(gameSettings) do units.setChoice(kind, "game") end
    for _, set in ipairs(sets) do
      local options = {}
      for kind, setting in pairs(gameSettings) do options[setting] = set[kind] end
      settings.setState(options)
      t.frames(5)
      for kind in pairs(gameSettings) do t.equal("follows the game: " .. set.name .. ", " .. kind, units.get(kind).id, set[kind]) end
    end
    settings.setState({uiUnitPower = "hp"})
    units.setChoice("power", "kw")
    t.equal("a unit picked here", units.get("power").id, "kw")
    settings.setState({uiUnitPower = "bhp"})
    t.equal("it stays when the game's changes", units.get("power").id, "kw")
    settings.setState({uiUnitPower = "kw"})
    settings.setState({uiUnitPower = "bhp"})
    t.equal("it follows the game again once both were the same", units.get("power").id, "bhp")
  end)},
  {name = "Units: sliders and small numbers", run = withUnits(function(t)
    local units = simpleTune_units
    local range = {min = 0, max = 27.34, stock = 14.52}
    units.setChoice("pressure", "bar")
    t.equal("the stock value", units.fromSlider("pressure", 1.0012, range), 14.52)
    t.equal("the end of the range", units.fromSlider("pressure", 1.885, range), 27.34)
    t.near("a round number", units.fromSlider("pressure", 1.5034, range), 1.5 / 0.0689476, 1e-6)
    units.setChoice("length", "metric")
    t.equal("no minus before a zero", units.text("length", -0.002, true), "0 cm")
    t.equal("a small loss", units.text("length", -0.012, true), "-1 cm")
    t.equal("a gain", units.text("length", 0.02, true), "+2 cm")
  end)}
}
