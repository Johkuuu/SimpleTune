-- SimpleTune (vehicle side): tire grip and pressure, for the front and rear wheels.
-- Responsibility: change them while driving. Has nothing to do with the engine, so it
-- works for every vehicle with tires.

local M = {}

local driveline = require("simpleTune/driveline")
local settingLimits = require("simpleTune/settingLimits")

local logTag = "simpleTune"
local pascalPerPSI = 6894.757
local seaLevelPressure = 101325 -- the game counts tire pressure from here
local settleTime = 0.5 -- seconds

local limits = {grip = {0.1, 5}} -- see settingLimits.lua; the pressure depends on the tires
local lowestPressure, highestPressure = 0.2, 3 -- times the stock pressure

local axles          -- {front = list of tires, rear = list of tires}
local settings       -- last settings received, see simpleTune/tireTuner.lua on the GE side
local isPending = false
local settleTimer    -- seconds until everything is applied once more, see update

-- The stock friction is kept with the node, as applyGrip changes the node's own values.
local function keepStockFriction(nodeId)
  local node = v.data.nodes[nodeId]
  if not node or node.simpleTuneStock then return end
  local friction = tonumber(node.frictionCoef) or 1
  node.simpleTuneStock = {friction = friction, sliding = tonumber(node.slidingFrictionCoef) or friction}
end

local function readTire(wheelId, wheel)
  for _, nodeId in pairs(wheel.treadNodes) do keepStockFriction(nodeId) end
  local pressureGroup = v.data.pressureGroups and v.data.pressureGroups[wheel.pressureGroup]
  local pressure = pressureGroup and tonumber(wheel.pressurePSI)
  return {
    wheelId = wheelId, treadNodes = wheel.treadNodes, sideBeams = wheel.sideBeams or {},
    pressureGroup = pressureGroup, pressure = pressure and pressure > 0 and pressure or nil
  }
end

local function getStockPressure(tires)
  for _, tire in ipairs(tires) do
    if tire.pressure then return tire.pressure end
  end
end

-- Must run before anything is changed.
function M.init()
  axles = {front = {}, rear = {}}
  for wheelId, wheel in pairs(v.data.wheels or {}) do
    if wheel.hasTire ~= false and not tableIsEmpty(wheel.treadNodes or {}) then
      table.insert(driveline.isFrontWheel(wheel.name) and axles.front or axles.rear, readTire(wheelId, wheel))
    end
  end
  for axle, name in pairs({front = "Front", rear = "Rear"}) do
    local stock = getStockPressure(axles[axle])
    limits["pressure" .. name] = stock and {stock * lowestPressure, stock * highestPressure} or nil
  end
end

-- Returns {front = {pressure = PSI or nil}, rear = ...}. An axle without tires is left out.
function M.getInfo()
  if not axles then return nil end
  local info = {}
  for name, tires in pairs(axles) do
    if #tires > 0 then info[name] = {pressure = getStockPressure(tires)} end
  end
  return info
end

-- The new friction also goes into the car's data, where other mods read the friction they
-- start from. Without it, a mod that scales the grip on snow would undo ours.
local function applyGrip(tire, grip)
  for _, nodeId in pairs(tire.treadNodes) do
    local node = v.data.nodes[nodeId]
    local stock = node.simpleTuneStock
    node.frictionCoef, node.slidingFrictionCoef = stock.friction * grip, stock.sliding * grip
    obj:setNodeFrictionSlidingCoefs(nodeId, node.frictionCoef, node.slidingFrictionCoef)
  end
end

-- Snow Anywhere reads the friction once and keeps it until the car is reset, so it is told
-- to read it again. It then puts its own snow factor on top of our grip.
local function refreshSnowMod()
  local snowGrip = rawget(_G, "snowWeatherGrip")
  if type(snowGrip) ~= "table" or type(snowGrip.onReset) ~= "function" then return end
  local ok, err = pcall(snowGrip.onReset)
  if not ok then log("W", logTag, "Could not pass the grip on to Snow Anywhere: " .. tostring(err)) end
end

-- The game's tires also get stiffer sidewalls with more pressure, so do the same. A tire at stock
-- is left alone, as some cars let the driver change its pressure from the cab: it is only written
-- to until it has settled at stock again.
local function applyPressure(tire, factor, isSettled)
  if not tire.pressure or factor == 1 and not tire.isPressureSet then return end
  tire.isPressureSet = factor ~= 1 or not isSettled
  obj:setGroupPressure(tire.pressureGroup, tire.pressure * factor * pascalPerPSI + seaLevelPressure)
  for _, beamId in pairs(tire.sideBeams) do
    local beam = v.data.beams[beamId]
    obj:setBeamSpringDamp(beamId, beam.beamSpring * factor, beam.beamDamp, -1, -1)
  end
end

local function isFlat(tire)
  local wheel = wheels.wheels[tire.wheelId]
  return wheel ~= nil and (wheel.isTireDeflated or wheel.isPunctured or wheel.isBroken)
end

local function applyAxle(tires, grip, pressure, isSettled)
  local stockPressure = getStockPressure(tires)
  local factor = pressure and stockPressure and pressure / stockPressure or 1
  for _, tire in ipairs(tires) do
    if not isFlat(tire) then
      applyGrip(tire, grip or 1)
      applyPressure(tire, factor, isSettled)
    end
  end
end

-- Settings are applied on the next frame. Untouched tires are left alone.
function M.apply(newSettings)
  newSettings = settingLimits.clean(newSettings, limits)
  isPending = axles ~= nil and (settings ~= nil or not tableIsEmpty(newSettings))
  if isPending then settings = newSettings end
end

function M.onReset()
  isPending = settings ~= nil
end

-- A tire changes its size with the pressure, which changes the pressure again. So
-- everything is applied a second time when the tire has settled.
function M.update(dt)
  local isSettled = not isPending
  if isPending then
    settleTimer = settleTime
  elseif settleTimer then
    settleTimer = settleTimer - dt
    if settleTimer > 0 then return end
    settleTimer = nil
  else
    return
  end
  isPending = false
  local ok, err = pcall(function()
    applyAxle(axles.front, settings.gripFront, settings.pressureFront, isSettled)
    applyAxle(axles.rear, settings.gripRear, settings.pressureRear, isSettled)
    refreshSnowMod()
  end)
  if not ok then log("E", logTag, "Could not change the tires: " .. tostring(err)) end
end

return M
