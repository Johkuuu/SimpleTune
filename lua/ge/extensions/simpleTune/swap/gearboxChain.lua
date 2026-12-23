-- SimpleTune: finds the gearbox among powertrain devices, together with the clutch or
-- torque converter that connects it to the engine. Used for the car and for the gearbox
-- that goes into it. The game's own code looks these devices up by name, so only parts
-- that use its names can be used.

local M = {}

M.gearboxName = "gearbox"
local engineName = "mainEngine"

-- What sits between the engine and each type of gearbox. A dual-clutch one has its
-- clutches inside and is driven by the engine directly.
local gearboxTypes = {
  manualGearbox = true, sequentialGearbox = true, automaticGearbox = true, dctGearbox = true, cvtGearbox = true
}
local couplingNames = {frictionClutch = "clutch", centrifugalClutch = "clutch", torqueConverter = "torqueConverter"}

function M.isGearbox(deviceType) return gearboxTypes[deviceType] == true end
function M.isCoupling(deviceType) return couplingNames[deviceType] ~= nil end

local function findDevice(devices, name)
  for key, device in pairs(devices) do
    if type(device) == "table" and device.name == name then return device, key end
  end
end

-- devices: a powertrain as the game has it once the car is loaded, a table of
-- {type, name, inputName, inputIndex}. Returns {gearbox, gearboxKey, coupling, couplingKey},
-- without the last two if the engine drives the gearbox directly. Raises an error if this
-- is not a gearbox behind a combustion engine.
function M.find(devices)
  if type(devices) ~= "table" then error("it has no powertrain") end
  local chain = {}
  chain.gearbox, chain.gearboxKey = findDevice(devices, M.gearboxName)
  if not chain.gearbox or not M.isGearbox(chain.gearbox.type) then error("it has no gearbox of a known type") end
  if chain.gearbox.inputName ~= engineName then
    chain.coupling, chain.couplingKey = findDevice(devices, chain.gearbox.inputName)
    local coupling = chain.coupling
    if not coupling or couplingNames[coupling.type] ~= coupling.name then error("its gearbox has no clutch or torque converter of a known type") end
    if coupling.inputName ~= engineName then error("its gearbox is not driven by the engine") end
  end
  return chain
end

return M
