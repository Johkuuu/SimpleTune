-- SimpleTune (vehicle side): the car's own drive modes for its dampers and sway bars.
-- Responsibility: tell how much stiffer than stock the active mode makes each of them, and
-- when that changes. The game writes a mode once, over anything else that was set.

local M = {}

local upvalues = require("simpleTune/upvalues")

local dampers, bars = {}, {} -- ID of the beam or torsion bar -> what the active mode multiplies it by

-- What the game's controllers are called, the setting that names their mode, and the names of
-- the local variables that hold the modes and the IDs.
local kinds = {
  {typeName = "drivingDynamics/actuators/adaptiveDampers", key = "damperMode", setter = "setDamperMode",
    modes = "beamModes", ids = "dampBeams", factors = dampers},
  {typeName = "drivingDynamics/actuators/adaptiveTorsionBars", key = "torsionBarMode", setter = "setTorsionBarMode",
    modes = "torsionBarModes", ids = "torsionBars", factors = bars}
}

-- The mode that was set before this mod came into the car, nil if there is none.
local function findActiveMode(target, key)
  for _, driveModes in ipairs(controller.getControllersByType("driveModes")) do
    local mode = driveModes.getDriveModeData(driveModes.getCurrentDriveModeKey())
    for _, setting in pairs(mode and mode.settings or {}) do
      if setting.type == "controller" and setting.controllerName == target.name and setting[key] then return setting[key] end
    end
  end
end

local function follow(target, kind, onChange)
  local setParameters = target.setParameters
  local setter = upvalues.find(setParameters, kind.setter)
  local modes, ids = upvalues.find(setter, kind.modes), upvalues.find(setter, kind.ids)
  if type(modes) ~= "table" or type(ids) ~= "table" then return end

  local function takeOver(modeName)
    for _, id in ipairs(ids) do kind.factors[id] = modes[modeName] or kind.factors[id] end
  end

  takeOver(findActiveMode(target, kind.key))
  target.setParameters = function(parameters)
    setParameters(parameters)
    if type(parameters) ~= "table" or not parameters[kind.key] then return end
    takeOver(parameters[kind.key])
    onChange()
  end
end

-- onChange() is called right after the game has set a mode.
function M.init(onChange)
  for _, kind in ipairs(kinds) do
    for _, target in ipairs(controller.getControllersByType(kind.typeName)) do follow(target, kind, onChange) end
  end
end

-- See adaptiveDampers.lua and adaptiveTorsionBars.lua of the game for what is in it. Nil if the
-- car has no mode for this one.
function M.getDamperMode(id) return dampers[id] end
function M.getBarMode(id) return bars[id] end

return M
