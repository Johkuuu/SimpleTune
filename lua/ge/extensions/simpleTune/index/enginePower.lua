-- SimpleTune: works out an engine's peak torque and power from its part data.
-- These are the engine's own figures, without turbo, supercharger or upgrades.

local M = {}

local rpmToAV = math.pi / 30

-- Some engines keep the curve in a CSV file: "$=include('vehicles/....csv')"
local function readCurveFile(expression)
  local path = expression:match("include%(%s*['\"]([^'\"]+)['\"]")
  local text = path and readFile(path:sub(1, 1) == "/" and path or "/" .. path)
  local rows = {}
  for rpm, torque in (text or ""):gmatch("([%d%.]+)%s*,%s*(%-?[%d%.]+)") do
    table.insert(rows, {tonumber(rpm), tonumber(torque)})
  end
  return rows
end

-- Returns nil if the curve has no usable points.
function M.getPeaks(engine)
  local curve = engine.torque
  if type(curve) == "string" then curve = readCurveFile(curve) end
  if type(curve) ~= "table" then return nil end

  local friction = tonumber(engine.friction) or 0
  local dynamicFriction = tonumber(engine.dynamicFriction) or 0
  local maxRPM = tonumber(engine.maxRPM) or math.huge
  local peaks = {torque = 0, powerKW = 0}

  for _, row in ipairs(curve) do
    local rpm, torque = row[1], row[2]
    if type(rpm) == "number" and type(torque) == "number" and rpm <= maxRPM then
      local av = rpm * rpmToAV
      local netTorque = torque - friction - dynamicFriction * av -- same as the game's own torque graph
      peaks.torque = math.max(peaks.torque, netTorque)
      peaks.powerKW = math.max(peaks.powerKW, netTorque * av / 1000)
    end
  end
  return peaks.torque > 0 and peaks or nil
end

return M
