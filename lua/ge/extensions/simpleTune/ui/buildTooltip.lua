-- SimpleTune: the text that says what a saved build holds, shown when the mouse rests on it.

local M = {}

local gearRatios = require("simpleTune/gearRatios")
local launchSettings = require("simpleTune/launchSettings")

local function describeTune(settings)
  -- "%.0f" rounds. "%d" cuts off, and 1.15 * 100 is a hair under 115.
  local text = string.format("%.0f%% power", (tonumber(settings.power) or 1) * 100)
  if tonumber(settings.revLimit) then text = text .. string.format(", %.0f RPM", settings.revLimit) end
  if tonumber(settings.regen) then text = text .. string.format(", %.0f%% motor braking", settings.regen * 100) end
  if tonumber(settings.gearing) then text = text .. string.format(", %.0f%% gearing", settings.gearing * 100) end
  if gearRatios.isAnySet(settings) then text = text .. ", own gear ratios" end
  if settings.launch then text = text .. ", launch control" end
  if launchSettings.isAnyBoostSet(settings) then text = text .. ", own boost per gear" end
  if settings.indestructible then text = text .. ", indestructible" end
  if settings.exhaust == "straight" then text = text .. ", straight pipe" end
  return text
end

local function describeGrip(tires)
  return string.format("front %.0f%%, rear %.0f%%", (tonumber(tires.gripFront) or 1) * 100, (tonumber(tires.gripRear) or 1) * 100)
end

-- Stock values are not saved, so only changed ones are listed.
local function describeChassis(chassis)
  local parts = {}
  local front, rear = tonumber(chassis.stiffnessFront), tonumber(chassis.stiffnessRear)
  if front or rear then
    table.insert(parts, string.format("stiffness %.0f%% / %.0f%%", (front or 1) * 100, (rear or 1) * 100))
  end
  front, rear = tonumber(chassis.heightFront), tonumber(chassis.heightRear)
  if front or rear then
    local units = simpleTune_units
    table.insert(parts, "height " .. units.text("length", front or 0, true) .. " / " .. units.text("length", rear or 0, true))
  end
  if tonumber(chassis.brakeForce) then table.insert(parts, string.format("brakes %.0f%%", chassis.brakeForce * 100)) end
  return #parts > 0 and table.concat(parts, ", ") or "changed"
end

local function describeBody(body)
  local parts = {}
  if tonumber(body.weight) then table.insert(parts, string.format("weight %.0f%%", body.weight * 100)) end
  local front, rear = tonumber(body.downforceFront) or 0, tonumber(body.downforceRear) or 0
  if front + rear > 0 then
    table.insert(parts, "downforce " .. simpleTune_units.text("weight", front) .. " / " .. simpleTune_units.text("weight", rear))
  end
  if tonumber(body.drag) then table.insert(parts, string.format("air resistance %.0f%%", body.drag * 100)) end
  return #parts > 0 and table.concat(parts, ", ") or "changed"
end

local maxPartLines = 15 -- a build lists every part, which can be taller than the screen

local function makeTooltip(setup)
  local lines = {"Engine: " .. tostring(setup.engine or "-")}
  if setup.build then
    table.insert(lines, 1, "Saved with: " .. tostring(setup.build.vehicleName))
    local details = type(setup.build.details) == "table" and setup.build.details or {}
    for i, line in ipairs(details) do
      if i > maxPartLines then
        table.insert(lines, string.format("and %d more parts", #details - maxPartLines))
        break
      end
      table.insert(lines, tostring(line))
    end
  end
  table.insert(lines, "Tune: " .. describeTune(setup.settings))
  local tires = setup.build and setup.build.tires
  if tires and not tableIsEmpty(tires) then table.insert(lines, "Grip: " .. describeGrip(tires)) end
  local chassis = setup.build and setup.build.chassis
  if chassis and not tableIsEmpty(chassis) then table.insert(lines, "Suspension: " .. describeChassis(chassis)) end
  local alignment = setup.build and setup.build.alignment
  if alignment and not tableIsEmpty(alignment) then table.insert(lines, "Wheel alignment: changed") end
  local body = setup.build and setup.build.body
  if body and not tableIsEmpty(body) then table.insert(lines, "Weight and aero: " .. describeBody(body)) end
  table.insert(lines, 1, setup.name) -- a long one is cut off in the list
  return table.concat(lines, "\n")
end

-- Made once per setup and unit revision, not every frame the mouse rests on it.
local tooltips, tooltipsRevision = setmetatable({}, {__mode = "k"}), nil

function M.get(setup)
  if simpleTune_units.revision() ~= tooltipsRevision then
    tooltipsRevision = simpleTune_units.revision()
    tooltips = setmetatable({}, {__mode = "k"})
  end
  tooltips[setup] = tooltips[setup] or makeTooltip(setup)
  return tooltips[setup]
end

return M
