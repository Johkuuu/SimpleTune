-- SimpleTune: which group a slot of the car belongs to. Every group has its own tab.
-- A new module only has to add its classifier here.

local M = {}

local classifiers = {
  drivetrain = require("simpleTune/drivetrain/drivetrainSlots"),
  suspension = require("simpleTune/suspension/suspensionSlots"),
  steering = require("simpleTune/steering/steeringSlots"),
  body = require("simpleTune/body/bodySlots"),
  tires = require("simpleTune/tires/tireSlots")
}

M.engine = "engine" -- everything that no other group claims

function M.newClassifier(groupId, ioCtx)
  return classifiers[groupId].newClassifier(ioCtx)
end

-- Returns a function (slotName, partNames) -> group id.
function M.newFinder(ioCtx)
  local classify = {}
  for groupId in pairs(classifiers) do classify[groupId] = M.newClassifier(groupId, ioCtx) end
  return function(slotName, partNames)
    for groupId, isInGroup in pairs(classify) do
      if isInGroup(slotName, partNames) then return groupId end
    end
    return M.engine
  end
end

return M
