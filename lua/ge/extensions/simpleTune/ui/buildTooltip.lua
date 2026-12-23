-- SimpleTune: the text that says what a saved build holds, shown when the mouse rests on it.

local M = {}

local gearRatios = require("simpleTune/gearRatios")
local launchSettings = require("simpleTune/launchSettings")

local function percent(value) return string.format("%.0f%%", value * 100) end
local function pressure(psi) return simpleTune_units.text("pressure", psi) end
local function height(meters) return simpleTune_units.text("length", meters, true) end
local function weight(kg) return simpleTune_units.text("weight", kg) end

-- Stock values are not saved, so only changed ones are listed.
local function add(parts, name, value, format)
  value = tonumber(value)
  if value then table.insert(parts, name .. " " .. format(value)) end
end

-- One setting for each axle. stock: what an axle without a value has, nil if that is not known.
local function addAxles(parts, name, front, rear, format, stock)
  front, rear = tonumber(front) or rear and stock, tonumber(rear) or front and stock
  if front and rear then
    table.insert(parts, name .. " " .. format(front) .. " / " .. format(rear))
  else
    add(parts, name .. " front", front, format)
    add(parts, name .. " rear", rear, format)
  end
end

local function describeTune(settings)
  -- "%.0f" rounds. "%d" cuts off, and 1.15 * 100 is a hair under 115.
  local parts = {string.format("%.0f%% power", (tonumber(settings.power) or 1) * 100)}
  if tonumber(settings.revLimit) then table.insert(parts, string.format("%.0f RPM", settings.revLimit)) end
  if tonumber(settings.revDrop) then table.insert(parts, string.format("limiter drop %.0f RPM", settings.revDrop)) end
  add(parts, "turbo", settings.turboPSI, pressure)
  add(parts, "supercharger", settings.superchargerPSI, pressure)
  if tonumber(settings.regen) then table.insert(parts, string.format("%.0f%% motor braking", settings.regen * 100)) end
  if tonumber(settings.gearing) then table.insert(parts, string.format("%.0f%% gearing", settings.gearing * 100)) end
  if gearRatios.isAnySet(settings) then table.insert(parts, "own gear ratios") end
  if tonumber(settings.rearPower) then table.insert(parts, string.format("%.0f%% power to the rear", settings.rearPower * 100)) end
  if settings.launch then table.insert(parts, "launch control") end
  if launchSettings.isAnyBoostSet(settings) then table.insert(parts, "own boost per gear") end
  if settings.indestructible then table.insert(parts, "indestructible") end
  if settings.exhaust == "straight" then table.insert(parts, "straight pipe") end
  return table.concat(parts, ", ")
end

local function describeTires(tires)
  local parts = {}
  addAxles(parts, "grip", tires.gripFront, tires.gripRear, percent, 1)
  addAxles(parts, "pressure", tires.pressureFront, tires.pressureRear, pressure)
  return parts
end

local function describeChassis(chassis)
  local parts = {}
  addAxles(parts, "stiffness", chassis.stiffnessFront, chassis.stiffnessRear, percent, 1)
  addAxles(parts, "damping", chassis.dampingFront, chassis.dampingRear, percent, 1)
  addAxles(parts, "sway bars", chassis.antiRollFront, chassis.antiRollRear, percent, 1)
  addAxles(parts, "height", chassis.heightFront, chassis.heightRear, height, 0)
  add(parts, "brakes", chassis.brakeForce, percent)
  add(parts, "brake balance", chassis.brakeBias, percent)
  add(parts, "handbrake", chassis.handbrake, percent)
  return parts
end

local function describeBody(body)
  local parts = {}
  add(parts, "weight", body.weight, percent)
  if tonumber(body.balance) then table.insert(parts, "weight balance") end
  addAxles(parts, "downforce", body.downforceFront, body.downforceRear, weight, 0)
  add(parts, "air resistance", body.drag, percent)
  return parts
end

local function addLine(lines, name, settings, describe)
  if type(settings) ~= "table" or tableIsEmpty(settings) then return end
  local parts = describe(settings)
  table.insert(lines, name .. ": " .. (#parts > 0 and table.concat(parts, ", ") or "changed"))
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
  local build = setup.build or {}
  addLine(lines, "Tires", build.tires, describeTires)
  addLine(lines, "Suspension", build.chassis, describeChassis)
  if build.alignment and not tableIsEmpty(build.alignment) then table.insert(lines, "Wheel alignment: changed") end
  addLine(lines, "Weight and aero", build.body, describeBody)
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
