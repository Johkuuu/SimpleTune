-- SimpleTune (vehicle side): finds the springs, dampers and sway bars.
-- Responsibility: read them from the vehicle's data. Nothing is changed here.
--
-- A car has no list of its springs. They are recognized by the part they come from
-- and by being preloaded: only beams that carry the car's weight are.

local M = {}

local driveline = require("simpleTune/driveline")

local abs = math.abs

local boundedBeam, lBeam = 2, 4 -- beam types, see lua/common/jbeam/loader.lua

local minSpring, maxSpring = 1000, 700000 -- N/m; anything stiffer is a rigid link
local minDamp = 300
local maxDamperSpring = 50000 -- N/m; stiffer ones are the bump stops
local minPreload = 0.002

local partWords = {"coilover", "spring", "strut", "leaf", "shock", "damper", "suspension"}
local otherWords = {"canopy", "brace", "strut_bar", "strutbar", "hood", "trunk", "tailgate", "steer", "cabsusp", "seat"}
local swayBarWords = {"swaybar", "antiroll"}

local function containsAny(text, words)
  for _, word in ipairs(words) do
    if text:find(word, 1, true) then return true end
  end
  return false
end

local function isSuspensionPart(partName)
  return containsAny(partName, partWords) and not containsAny(partName, otherWords)
end

-- Bypass shocks set their own damping all the time, so leave them alone.
local function getBypassNames()
  local names = {}
  for _, controller in pairs(v.data.controller or {}) do
    local section = controller.fileName == "bypassDampers" and v.data[controller.name]
    for _, damper in pairs(section and tableFromHeaderTable(section.dampers or {}) or {}) do names[damper.beamName or ""] = true end
  end
  return names
end

-- Hydraulics set the length of their beams, and pumps like those of a lowrider the stiffness
-- too, so they are no springs to tune. Returns a function: beam -> true if it is one of them.
local function newHydraulicsFinder()
  local names, ids = {}, {}
  for _, controller in pairs(v.data.controller or {}) do
    if controller.fileName == "hydraulicSuspension" then
      local options = v.data[controller.name]
      local section = v.data[controller.hydraulicBeams or type(options) == "table" and options.hydraulicBeams or "hydraulicsData"]
      for _, row in pairs(type(section) == "table" and section or {}) do
        if type(row) == "table" and row.beamName then names[row.beamName] = true end
      end
    end
  end
  for _, hydro in pairs(v.data.hydros or {}) do
    if hydro.beamCID then ids[hydro.beamCID] = true end
  end
  return function(beam) return ids[beam.cid] or beam.name and names[beam.name] or false end
end

-- Returns a function: node ID -> "front" or "rear", going by the closest wheel.
local function newAxleFinder()
  local axles = {}
  for _, wheel in pairs(v.data.wheels or {}) do
    local node = v.data.nodes[wheel.node1]
    if node then table.insert(axles, {y = node.pos.y, name = driveline.isFrontWheel(wheel.name) and "front" or "rear"}) end
  end
  return function(nodeId)
    local y = v.data.nodes[nodeId].pos.y
    local closest, distance = nil, math.huge
    for _, axle in ipairs(axles) do
      if abs(axle.y - y) < distance then closest, distance = axle.name, abs(axle.y - y) end
    end
    return closest
  end
end

local function getLength(beam)
  return vec3(v.data.nodes[beam.id1].pos):distance(vec3(v.data.nodes[beam.id2].pos))
end

local function readSpring(beam, partName)
  local spring = tonumber(beam.beamSpring)
  if not spring or spring < minSpring or spring > maxSpring then return nil end
  local preload = (tonumber(beam.beamPrecompression) or 1) - 1
  local tag = tostring(beam.vkTag or beam.name or "")
  local isTagged = tag:find("^spring") or tag:find("^coilover")
  if not isTagged and not (isSuspensionPart(partName) and abs(preload) > minPreload) then return nil end
  local expansion = tonumber(beam.springExpansion)
  if beam.beamType == lBeam then expansion = expansion or spring end
  return {
    id = beam.cid, length = getLength(beam), preload = preload, spring = spring,
    springExpansion = expansion, damp = tonumber(beam.beamDamp) or 0
  }
end

local function readDamper(beam, partName, bypassNames)
  if beam.beamType ~= boundedBeam or bypassNames[beam.name or false] or not isSuspensionPart(partName) then return nil end
  local damp = tonumber(beam.beamDamp) or 0
  if damp < minDamp or (tonumber(beam.beamSpring) or 0) > maxDamperSpring then return nil end
  local rebound = beam.beamDampRebound or damp
  local split = beam.beamDampVelocitySplit or math.huge
  return {
    id = beam.cid, damp = damp, rebound = rebound, fast = beam.beamDampFast or damp,
    reboundFast = beam.beamDampReboundFast or rebound, split = split, splitRebound = beam.beamDampVelocitySplitRebound or split
  }
end

-- Distance between the moving end of a torsion bar and the axis it turns around.
local function getLeverArm(bar)
  local nodes = v.data.nodes
  local tip, axisStart, axisEnd = vec3(nodes[bar.id1].pos), vec3(nodes[bar.id2].pos), vec3(nodes[bar.id3].pos)
  return tip:distanceToLine(axisStart, axisEnd)
end

-- Some cars use torsion bars as main springs.
local function readTorsionSpring(bar, partName)
  local angle = tonumber(bar.precompressionAngle) or 0
  if abs(angle) < minPreload or not partName:find("spring", 1, true) then return nil end
  return {id = bar.cid, spring = bar.spring, damp = bar.damp or 0, angle = angle, arm = math.max(getLeverArm(bar), 0.05)}
end

local function newAxle()
  return {springs = {}, dampers = {}, torsionSprings = {}, swayBars = {}}
end

-- Returns {front = axle, rear = axle}, see newAxle.
function M.read()
  local axles = {front = newAxle(), rear = newAxle()}
  local findAxle, bypassNames, isHydraulic = newAxleFinder(), getBypassNames(), newHydraulicsFinder()

  local function add(list, nodeId, item)
    local axle = item and axles[findAxle(nodeId)]
    if axle then table.insert(axle[list], item) end
  end

  for _, beam in pairs(v.data.beams or {}) do
    if beam.partOrigin and not beam.wheelID and not isHydraulic(beam) and v.data.nodes[beam.id1] and v.data.nodes[beam.id2] then
      local partName = beam.partOrigin:lower()
      add("springs", beam.id1, readSpring(beam, partName))
      add("dampers", beam.id1, readDamper(beam, partName, bypassNames))
    end
  end
  for _, bar in pairs(v.data.torsionbars or {}) do
    local partName = tostring(bar.partOrigin):lower()
    if containsAny(partName, swayBarWords) then
      add("swayBars", bar.id1, {id = bar.cid, spring = bar.spring, damp = bar.damp or 0})
    else
      add("torsionSprings", bar.id1, readTorsionSpring(bar, partName))
    end
  end
  return axles
end

return M
