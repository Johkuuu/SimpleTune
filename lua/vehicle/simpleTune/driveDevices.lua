-- SimpleTune (vehicle side): which drivetrain devices are connected to an engine.
-- Responsibility: report every device with its outputs and whether it gets drive.
-- The game side uses it to tell parts that do nothing, for example a front
-- differential behind a rear-wheel-drive transfer case.

local M = {}

local sources = {combustionEngine = true, electricMotor = true}
local maxDepth = 50 -- a drivetrain is never this long, so this only stops a loop

-- The game gives a device without a usable input a placeholder parent.
local function isDriven(device, depth)
  if sources[device.type] then return true end
  local parent = device.parent
  if not parent or parent.isFake or depth > maxDepth then return false end
  return isDriven(parent, depth + 1)
end

-- Returns device name -> {driven, ports = list of output numbers}.
function M.read()
  local result = {}
  for _, device in pairs(powertrain.getDevices()) do
    local ports = {}
    for port in pairs(device.outputPorts or {}) do
      if type(port) == "number" then table.insert(ports, port) end
    end
    if type(device.name) == "string" then result[device.name] = {driven = isDriven(device, 0), ports = ports} end
  end
  return result
end

return M
