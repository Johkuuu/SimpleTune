-- SimpleTune: another transfer case takes the drive from an axle and gives it back. What has no
-- drive goes or is hidden, and has to be there again once the car's own part is back. In every car of the game
-- that can choose. About half an hour; one car with "drivetrain:roamer".

local robot = simpleTuneTest.include("carRobot.lua")

local maxOptions = 4

-- path: nil for the first one. A transfer case can bring slots of the same kind with it.
local function findSlot(path)
  for _, slot in ipairs(simpleTune_drivetrain.getShownSlots() or {}) do
    if slot.category == "transferCase" and #slot.options > 1 and (not path or slot.path == path) then return slot end
  end
end

-- slot path -> part, only what belongs on an axle that has drive. Some cars keep the differential
-- of the other axle, as its slot can't be empty. It is only hidden then.
local function readAxles()
  local parts = {}
  for _, slot in ipairs(simpleTune_drivetrain.getShownSlots() or {}) do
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

-- Returns how many parts the axles have with this transfer case, nil if there is no choice any more.
local function tryPart(t, path, part)
  fit(t, findSlot(path), part)
  local slot = findSlot(path)
  t.equal(part .. ": is in the car", slot and slot.chosen, part)
  return slot and countFitted(readAxles())
end

-- Two clicks before the car has come back from the first. It still has the first part from before, and
-- nothing on the axles that don't get any drive from it.
local function fitBothAtOnce(t, path, first, second)
  local slot = findSlot(path)
  local function getOption(part)
    for _, option in ipairs(slot.options) do if option.part == part then return option end end
  end
  t.rebuild("two clicks", function()
    simpleTune_drivetrain.fit(slot, getOption(first))
    simpleTune_drivetrain.fit(slot, getOption(second))
  end)
  t.sleep(1.5)
  return countFitted(readAxles())
end

local function testCar(t, model, config)
  t.spawn(model, config)
  local slot = findSlot()
  if not slot then return t.note("no choice of transfer cases") end
  t.tab("engine")
  local own, stock, tried, different = slot.chosen, countFitted(readAxles()), 0, 0
  for _, option in ipairs(slot.options) do
    if option.part ~= own and option.part ~= "" and tried < maxOptions then
      tried = tried + 1
      local first = tryPart(t, slot.path, option.part)
      local back = first and tryPart(t, slot.path, own)
      t.equal(option.part .. " and back: as many axle parts as before", back, stock)
      if not back then return end
      if first ~= stock then
        different = different + 1
        t.equal(option.part .. " once more: as many axle parts as the first time", tryPart(t, slot.path, option.part), first)
        t.equal(option.part .. " and back at once: as many axle parts as before", fitBothAtOnce(t, slot.path, option.part, own), stock)
      end
    end
  end
  t.note(string.format("%d tried, %d of them drive other axles than the car's own", tried, different))
end

local tests = {}
for _, model in ipairs(robot.getModels()) do
  if model.type == "Car" or model.type == "Truck" then
    table.insert(tests, {name = "Drivetrain: " .. model.key, run = function(t) testCar(t, model.key, model.config) end})
  end
end
return tests
