-- SimpleTune (vehicle side): keeps numbers that no car can take away from its physics.
-- Responsibility: check the settings of the suspension, brakes, tires, weight and aero, so that
-- the car doesn't rely on its caller. The real ranges are up to the tuners on the GE side and are
-- narrower: whatever is outside of these is a mistake, not a wish. So it is left out, which
-- means stock, and not moved to the nearest value that would do.

local M = {}

local logTag = "simpleTune"

-- "stiffnessFront" and "stiffnessRear" share the limits of "stiffness", unless they have their own.
local function find(limits, name)
  return limits[name] or limits[name:match("^(.-)Front$") or name:match("^(.-)Rear$") or name]
end

-- "Not a number" passes neither comparison.
local function isWithin(value, range)
  return type(value) == "number" and value >= range[1] and value <= range[2]
end

-- settings: name -> number, as sent by the GE side. limits: name -> {lowest, highest}.
-- Returns a new table. A setting without limits is not known here and is left out as well.
function M.clean(settings, limits)
  local clean, refused = {}, {}
  for name, value in pairs(type(settings) == "table" and settings or {}) do
    local range = type(name) == "string" and find(limits, name)
    if range and isWithin(value, range) then
      clean[name] = value
    elseif range then
      table.insert(refused, name .. " = " .. tostring(value))
    end
  end
  if #refused > 0 then
    log("W", logTag, "Left at stock, as no car can take these settings: " .. table.concat(refused, ", "))
  end
  return clean
end

return M
