-- SimpleTune: makes the car's engine as heavy as the engine that was swapped in.
-- The engine's nodes stay where they are and get heavier or lighter together, so the weight
-- changes in the place where this car has its engine. Everything else keeps its weight.

local M = {}

local engineName = "mainEngine"
local leastWeight = 1 -- kg, less than this is no engine but a part that says nothing about it
-- kg, what an engine can weigh. Those of the game go from 36 (a small three-cylinder) to 2505 (a dump
-- truck), and any of them may go into any car. So the limit is one for the engine, not for how much
-- heavier or lighter it is than the car's own: a truck's engine in a small car can be 13 times as heavy.
local lightestEngine, heaviestEngine = 10, 5000
local defaultSpring, defaultDamp, defaultDeform = 4300000, 580, 220000 -- the game's own, see its jbeam/loader.lua

local springKeys = {"beamSpring", "beamLimitSpring", "springExpansion"}
local dampKeys = {"beamDamp", "beamLimitDamp", "beamDampFast", "beamDampRebound", "beamDampReboundFast", "dampExpansion"}
local strengthKeys = {"beamDeform", "beamStrength"} -- the force that bends or breaks a beam

-- The part that holds the car's own engine. Nil if the whole car is one part, because its
-- nodes are then not only the engine's.
local function findEnginePart(vehicle)
  for _, device in pairs(vehicle.powertrain or {}) do
    if type(device) == "table" and device.name == engineName then
      local part = device.partOrigin
      return part ~= (vehicle.options or {}).partOrigin and part or nil
    end
  end
end

local function getScale(node) return tonumber(node.scalenodeWeight) or 1 end -- applied by the game later on

-- Returns the engine's nodes (number -> node) and their weight.
local function findNodes(vehicle, part)
  local nodes, weight = {}, 0
  for _, node in pairs(vehicle.nodes or {}) do
    if type(node) == "table" and node.partOrigin == part and node.cid and tonumber(node.nodeWeight) then
      nodes[node.cid] = node
      weight = weight + node.nodeWeight * getScale(node)
    end
  end
  return nodes, weight
end

local function scaleKeys(beam, keys, factor)
  for _, key in ipairs(keys) do
    if type(beam[key]) == "number" then beam[key] = beam[key] * factor end
  end
end

-- The physics blow up when a node is too light for the springs attached to it, and the game's
-- cars are built close to that limit. So the springs inside the engine always follow its
-- weight. Those that hold it in the car only do when it gets lighter: made stiffer, they would
-- be too stiff for the car's body at their other end. For a heavier engine they are made
-- stronger instead, or it would tear itself off its mounts.
local function matchBeams(vehicle, nodes, factor)
  for _, beam in pairs(vehicle.beams or {}) do
    if type(beam) == "table" then
      local isFirst, isSecond = nodes[beam.id1] ~= nil, nodes[beam.id2] ~= nil
      if isFirst and isSecond or factor < 1 and (isFirst or isSecond) then
        beam.beamSpring, beam.beamDamp = beam.beamSpring or defaultSpring, beam.beamDamp or defaultDamp
        scaleKeys(beam, springKeys, factor)
        scaleKeys(beam, dampKeys, factor)
      elseif isFirst or isSecond then
        beam.beamDeform = beam.beamDeform or defaultDeform
        scaleKeys(beam, strengthKeys, factor)
      end
    end
  end
end

-- vehicle: the game's vehicle data while it is being assembled. weight: of the new engine in
-- kg, see index/engineWeight.lua. Returns {own, new} in kg, or nil with the car untouched if
-- one of the two is not known.
function M.apply(vehicle, weight)
  local part = findEnginePart(vehicle)
  if not weight or weight < leastWeight or not part then return nil end
  local nodes, own = findNodes(vehicle, part)
  if own < leastWeight then return nil end
  local new = math.min(math.max(weight, lightestEngine), heaviestEngine)
  if new ~= weight then
    log("W", "simpleTune", string.format("The new engine would weigh %.0f kg, which can't be right. It is taken as %.0f kg", weight, new))
  end
  local factor = new / own
  for _, node in pairs(nodes) do node.nodeWeight = node.nodeWeight * factor end
  matchBeams(vehicle, nodes, factor)
  return {own = own, new = new}
end

return M
