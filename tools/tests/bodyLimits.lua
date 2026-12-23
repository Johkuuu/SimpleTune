-- SimpleTune: can the physics of a car take the ends of the weight sliders? The body as heavy and as
-- light as it gets, with the weight moved as far as it goes, standing still and after a reset.
-- One test per vehicle, about 20 seconds each. Run one with "bodyLimits:etk800".

local robot = simpleTuneTest.include("carRobot.lua")

local function getMass(t)
  return t.car([[
    local mass = 0
    for _, node in pairs(v.data.nodes) do mass = mass + obj:getNodeMass(node.cid) end
    return mass]])
end

local function tryLimits(t, weightEnd, balanceEnd)
  simpleTune_bodyTuner.reset()
  local ranges = simpleTune_bodyTuner.getRanges()
  if not ranges or not ranges.weight then return end
  simpleTune_bodyTuner.change({weight = ranges.weight[weightEnd]})
  ranges = simpleTune_bodyTuner.getRanges()
  if ranges.balance then simpleTune_bodyTuner.change({balance = ranges.balance[balanceEnd]}) end
  local what = string.format("weight %s, balance %s", ranges.weight[weightEnd], ranges.balance and ranges.balance[balanceEnd] or "-")
  t.sleep(1.5)
  local mass = getMass(t)
  t.check(what .. ": standing", mass and mass == mass)
  be:resetVehicle(0)
  t.sleep(2.5) -- the settings are applied again once the car has settled
  t.near(what .. ": the same weight after a reset", getMass(t), mass, 0.01)
end

local function testCar(t, model, config)
  t.spawn(model, config)
  t.sleep(1.5)
  local ranges = simpleTune_bodyTuner.getRanges()
  if ranges and ranges.weight then
    local balance = ranges.balance or {}
    t.note(string.format("weight from %.2f, balance %s to %s", ranges.weight.min, tostring(balance.min), tostring(balance.max)))
  end
  for _, ends in ipairs({{"stock", "max"}, {"stock", "min"}, {"max", "max"}, {"max", "min"}, {"min", "stock"}}) do
    tryLimits(t, ends[1], ends[2])
  end
  simpleTune_bodyTuner.reset()
  t.sleep(0.5)
end

local tests = {}
for _, model in ipairs(robot.getModels()) do
  if model.type ~= "Prop" then
    table.insert(tests, {name = "Weight limits: " .. model.key, run = function(t) testCar(t, model.key, model.config) end})
  end
end
return tests
