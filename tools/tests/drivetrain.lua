-- SimpleTune: another transfer case takes the drive from an axle and gives it back. What has no
-- drive goes, and has to be there again once the car's own part is back. In every car of the game
-- that can choose. About 3 minutes; one car with "drivetrain:roamer".

local robot = simpleTuneTest.include("carRobot.lua")

local maxOptions = 4

local function findSlot()
  for _, slot in ipairs(simpleTune_drivetrain.getShownSlots() or {}) do
    if slot.category == "transferCase" and #slot.options > 1 then return slot end
  end
end

-- slot path -> part, only what belongs on an axle.
local function readAxles()
  local parts = {}
  for _, slot in ipairs(simpleTune_drivetrain.getSlots() or {}) do
    if slot.category == "differential" or slot.category == "finalDrive" then parts[slot.path] = slot.chosen end
  end
  return parts
end

local function countFitted(parts)
  local count = 0
  for _, part in pairs(parts) do if part ~= "" then count = count + 1 end end
  return count
end

local function fit(t, slot, part)
  for _, option in ipairs(slot.options) do
    if option.part == part then
      t.rebuild(slot.label .. ": " .. part, function() simpleTune_drivetrain.fit(slot, option) end)
      t.sleep(1.5) -- the other axle follows with a rebuild of its own
      return
    end
  end
  error(part .. " is not on offer", 0)
end

local function testCar(t, model, config)
  t.spawn(model, config)
  local slot = findSlot()
  if not slot then return t.note("no choice of transfer cases") end
  t.tab("engine")
  local own, stock, tried, lost = slot.chosen, readAxles(), 0, 0
  for _, option in ipairs(slot.options) do
    if option.part ~= own and option.part ~= "" and tried < maxOptions then
      tried = tried + 1
      fit(t, slot, option.part)
      local fitted = countFitted(readAxles())
      if fitted < countFitted(stock) then lost = lost + 1 end
      slot = findSlot()
      t.check(option.part .. ": the choice is still there", slot ~= nil)
      if not slot then return end
      t.equal(option.part .. ": is in the car", slot.chosen, option.part)
      fit(t, slot, own)
      slot = findSlot()
      t.equal(option.part .. ": the car's own is back", slot and slot.chosen, own)
      t.equal(option.part .. ": as many axle parts as before", countFitted(readAxles()), countFitted(stock))
      if not slot then return end
    end
  end
  t.note(string.format("%d tried, %d of them took parts off an axle", tried, lost))
end

local tests = {}
for _, model in ipairs(robot.getModels()) do
  if model.type == "Car" or model.type == "Truck" then
    table.insert(tests, {name = "Drivetrain: " .. model.key, run = function(t) testCar(t, model.key, model.config) end})
  end
end
return tests
