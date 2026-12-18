-- SimpleTune (vehicle side): clutch strength.
-- Responsibility: let clutches and torque converters hold a stronger engine.
-- The game sizes them once, for the engine's original torque.

local M = {}

local sqrt, max = math.sqrt, math.max

-- Fields that limit how much torque each device type can pass on.
local torqueFields = {
  frictionClutch = {"lockTorque"},
  centrifugalClutch = {"lockTorque"},
  dctGearbox = {"lockTorque"},
  torqueConverter = {"converterTorque", "lockupClutchTorque"},
  viscousClutch = {"viscousTorque"}
}

-- Same formulas as the game uses when it sets the devices up.
local function getSpringAngle(torque, spring)
  return sqrt(torque / spring) + max(torque / spring - 1, 0)
end

local updateAngles = {
  frictionClutch = function(d) d.maxClutchAngle = getSpringAngle(d.lockTorque, d.lockSpring) end,
  centrifugalClutch = function(d) d.maxClutchAngle = getSpringAngle(d.lockTorque, d.lockSpring) end,
  dctGearbox = function(d)
    d.maxClutchAngle1 = d.lockTorque / d.lockSpring1
    d.maxClutchAngle2 = d.lockTorque / d.lockSpring2
  end,
  torqueConverter = function(d) d.maxLockupClutchAngle = d.lockupClutchTorque / d.lockupClutchSpring end
}

local clutches -- list of {device, stock = {field = torque}}

function M.init(engine)
  clutches = {}
  for _, device in pairs(powertrain.getDevices()) do
    local fields = device.parent == engine and torqueFields[device.type]
    if fields then
      local stock = {}
      for _, field in ipairs(fields) do stock[field] = device[field] end
      table.insert(clutches, {device = device, stock = stock})
    end
  end
end

-- torqueRatio: the engine's peak torque compared to stock. Never weakens a clutch.
function M.apply(torqueRatio)
  local factor = max(torqueRatio, 1)
  for _, clutch in ipairs(clutches) do
    for field, torque in pairs(clutch.stock) do
      clutch.device[field] = torque * factor
    end
    local updateAngle = updateAngles[clutch.device.type]
    if updateAngle then updateAngle(clutch.device) end
  end
end

return M
