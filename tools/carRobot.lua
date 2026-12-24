-- SimpleTune: what the big test runs (tests/allcars.lua, tests/monkey.lua) do with a car.
-- Responsibility: walk through every page and use every control with the mouse, and compare
-- the car and its config with what they were before. Developer tool, never packed.
--
-- All functions take the test kit t (see testKit.lua). Load it with t.include("carRobot.lua").

local M = {}

M.pages = {"engine", "parts", "quickTune", "launch", "dyno", "drivetrain", "gearbox", "tires", "suspension", "steering", "body", "liveData", "presets", "settings"}

-- Waiting -----------------------------------------------------------------------------

-- Waits until the car has reported and has not been rebuilt for a moment.
function M.settle(t, calmSeconds)
  local state = t.state
  t.wait("the car's report", function() return state().info end, 60)
  local info, clock = state().info, hptimer()
  while clock:stop() / 1000 < (calmSeconds or 0.6) do
    t.frames()
    if state().info ~= info then
      info, clock = t.wait("the car's report", function() return state().info end, 60), hptimer()
    end
  end
  return info
end

-- The car ----------------------------------------------------------------------------

local readCar = [[
  local out = {}
  local function add(name, value)
    if type(value) == "number" then out[name] = value == value and math.abs(value) < 1e300 and value or tostring(value) end
  end
  local keys = {"maxRPM", "maxPhysicalAV", "maxTorqueRating", "idleTorque", "revLimiterRPM", "revLimiterMaxAVOvershoot", "maxTorque", "maxPower",
    "lockTorque", "minGearRatio", "maxGearRatio", "instantAfterFireCoef", "sustainedAfterFireCoef", "maxWantedRegenTorque"}
  for name, device in pairs(powertrain.getDevices()) do
    for _, key in ipairs(keys) do add(name .. "." .. key, device[key]) end
    for i, ratio in pairs(type(device.gearRatios) == "table" and device.gearRatios or {}) do add(name .. ".gear" .. i, ratio) end
    local sum = 0
    for _, torque in pairs(type(device.torqueCurve) == "table" and device.torqueCurve or {}) do sum = sum + (tonumber(torque) or 0) end
    add(name .. ".torqueCurve", sum)
  end
  for _, wheel in pairs(wheels.wheels) do
    add("wheel " .. wheel.name .. ".brakeTorque", wheel.brakeTorque)
    add("wheel " .. wheel.name .. ".parkingTorque", wheel.parkingTorque)
  end
  local mass, friction = 0, 0
  for _, node in pairs(v.data.nodes) do
    mass = mass + (obj:getNodeMass(node.cid) or 0)
    friction = friction + (tonumber(node.frictionCoef) or 0)
  end
  add("node mass", mass)
  add("node friction", friction)
  return out]]

-- Numbers of the car that the sliders change, name -> number (or "inf").
function M.readCar(t) return t.car(readCar) end

-- Fails the test for each number that is not what it was.
function M.compareCars(t, what, before, now, tolerance)
  local different = {}
  for name, value in pairs(before) do
    local new = now[name]
    local isSame = new == value or type(new) == "number" and type(value) == "number"
      and math.abs(new - value) <= math.abs(value) * (tolerance or 0.002) + 1e-6
    if not isSame then table.insert(different, name .. " " .. tostring(value) .. " -> " .. tostring(new)) end
  end
  table.sort(different)
  t.check(what, #different == 0, #different .. " differ: " .. table.concat(different, "; ", 1, math.min(#different, 6)))
end

-- The parts and tuning values of the car's config, as "path" -> part and "$name" -> value.
function M.readConfig(t)
  local data, out = core_vehicle_manager.getVehicleData(t.state().vehicleId), {}
  local function walk(tree, path)
    for id, slot in pairs(type(tree) == "table" and tree or {}) do
      if type(slot) == "table" then
        out[path .. id] = slot.chosenPartName or ""
        walk(slot.children, path .. id .. "/")
      end
    end
  end
  walk(data.config.partsTree and data.config.partsTree.children, "/")
  -- What the car really uses: a value that is left out of the config is the part's own.
  for name, variable in pairs(data.vdata.variables or {}) do out[name] = variable.val end
  return out
end

function M.compareConfigs(t, what, before, now)
  local different = {}
  for name in pairs(tableMerge(shallowcopy(before), now)) do
    local a, b = before[name], now[name]
    if a ~= b and not (type(a) == "number" and type(b) == "number" and math.abs(a - b) < 1e-6) then
      table.insert(different, name .. " " .. tostring(a) .. " -> " .. tostring(b))
    end
  end
  table.sort(different)
  t.check(what, #different == 0, #different .. " differ: " .. table.concat(different, "; ", 1, math.min(#different, 6)))
end

-- True for a table without a number that is not finite, at any depth. Returns the name of a bad one.
function M.findBadNumber(data, name, seen)
  seen = seen or {}
  if type(data) == "number" then return (data ~= data or math.abs(data) == math.huge) and name or nil end
  if type(data) ~= "table" or seen[data] then return nil end
  seen[data] = true
  for key, value in pairs(data) do
    local bad = M.findBadNumber(value, name .. "." .. tostring(key), seen)
    if bad then return bad end
  end
end

-- The widgets -------------------------------------------------------------------------

-- The page is scrolled with the mouse wheel until the widget is well inside it.
function M.reach(t, label)
  local area, standing = t.pageArea(), 0
  for _ = 1, 60 do
    local item = t.find(label)
    local middle = (item[2] + item[4]) / 2
    local isAbove, isBelow = middle < area[2] + 12, middle > area[4] - 12
    if not isAbove and not isBelow then return item end
    t.wheel(area, isAbove and 1 or -1)
    local now = t.find(label)
    standing = now[2] == item[2] and standing + 1 or 0
    if standing > 2 then return now end -- the page is at its end
  end
  return t.find(label)
end

local function isPageWidget(item, area)
  return item[1] >= area[1] - 1 and item[3] <= area[3] + 1 and not item.combo
end

-- The widgets of the page itself, without the menu and the page choice above it.
function M.getWidgets(t, kind)
  local area, list = t.pageArea(), {}
  for _, item in ipairs(t.items(kind)) do
    if isPageWidget(item, area) and not item.label:find("^##simpleTuneEntry") and item.isOnPage then table.insert(list, item) end
  end
  return list
end

local function dragTo(t, label, share)
  M.reach(t, label)
  t.drag(label, share > 0.5 and 0.4 or 0.6, share)
  t.frames(2)
end

-- Drags every slider of the page to a place and checks that it then shows that value.
-- Returns how many there were.
function M.dragSliders(t, page, share)
  local labels = {}
  for _, item in ipairs(M.getWidgets(t, "SliderFloat")) do table.insert(labels, item.label) end
  for _, label in ipairs(labels) do
    dragTo(t, label, share)
    if page == "steering" then M.settle(t) end -- these rebuild the car
    local ok, item = pcall(t.find, label)
    if t.check(page .. ": " .. label .. " is still there", ok) then
      local wanted, range = item.min + (item.max - item.min) * share, item.max - item.min
      local isWhole = item.value == math.floor(item.value)
      local step = range >= 10 and 1 or range >= 2 and isWhole and 0.5 or 0 -- many settings are set in whole steps of what is on show
      t.check(string.format("%s: %s follows the mouse to %d %%", page, label, share * 100), math.abs(item.value - wanted) <= range * 0.04 + step + 1e-6,
        string.format("shows %.4g, expected about %.4g, range %.4g to %.4g%s", item.value, wanted, item.min, item.max, item.isVisible and "" or ", out of view"))
    end
  end
  return #labels
end

-- Clicks every switch of the page twice, so that it ends as it was.
function M.clickSwitches(t)
  local labels = {}
  for _, item in ipairs(M.getWidgets(t, "InvisibleButton")) do
    if not item.label:find("##", 1, true) then table.insert(labels, item.label) end
  end
  for _, label in ipairs(labels) do
    for _ = 1, 2 do
      M.reach(t, label)
      t.click(label, 0.1)
      M.settle(t, 0.2)
    end
  end
  return #labels
end

function M.clickStockButtons(t)
  local count = 0
  for _, item in ipairs(M.getWidgets(t, "Button")) do
    if item.label:find("^Stock") or item.label:find("^Restore stock") then
      M.reach(t, item.label)
      t.click(item.label)
      M.settle(t, 0.3)
      count = count + 1
    end
  end
  return count
end

-- Scrolls the page to its end and back, so that all of it is drawn once.
function M.scrollThrough(t)
  local area = t.pageArea()
  for _ = 1, 5 do t.wheel(area, -8) end
  for _ = 1, 5 do t.wheel(area, 8) end
end

-- Everything the player can set with sliders, back to stock without the window.
function M.resetSliders()
  simpleTune_tuner.setAll({})
  simpleTune_tireTuner.reset()
  simpleTune_chassisTuner.reset()
  simpleTune_bodyTuner.reset()
end

-- The game itself (0.41) stops the trailer with a Lua error as soon as it appears, also without
-- SimpleTune. The unicycle is the player on foot, who has nothing to tune (see chaos.lua).
local skippedModels = {frameless_dump = true, unicycle = true}

-- Every model of the game and of the player's mods with its default configuration: cars first, props last.
function M.getModels()
  local list = {}
  for _, model in ipairs(core_vehicles.getModelList(true).models) do
    local config = type(model.default_pc) == "string" and model.default_pc:gsub("%.pc$", "") or nil
    -- The player can have configurations of a car whose mod is switched off.
    local hasFiles = config and #FS:findFiles("/vehicles/" .. model.key .. "/", "*.jbeam", -1, true, false) > 0
    if hasFiles and not skippedModels[model.key] then table.insert(list, {key = model.key, config = config, type = model.Type or "Prop"}) end
  end
  local order = {Car = 1, Truck = 2, ["Heavy Machinery"] = 3, Traffic = 4, Trailer = 5}
  table.sort(list, function(a, b)
    local first, second = order[a.type] or 9, order[b.type] or 9
    if first ~= second then return first < second end
    return a.key < b.key
  end)
  return list
end

-- A random number generator of its own, so that a run can be repeated with its seed.
function M.newRandom(seed)
  local value = seed % 2147483647
  if value <= 0 then value = value + 2147483646 end
  return function(from, to)
    value = value * 16807 % 2147483647
    local share = (value - 1) / 2147483646
    if not from then return share end
    return from + math.floor(share * (to - from + 1))
  end
end

function M.seedOf(text)
  local seed = 7
  for i = 1, #text do seed = (seed * 31 + text:byte(i)) % 2147483647 end
  return seed
end

return M
