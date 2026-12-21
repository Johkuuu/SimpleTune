-- SimpleTune (vehicle side): automatic shifting and the dashboard's redline.
-- Responsibility: move both along with the rev limit. The game only works them
-- out once, when the vehicle spawns.

local M = {}

local max, min = math.max, math.min
local upvalues = require("simpleTune/upvalues")

local logTag = "simpleTune"
local aboveIdle = 1.1  -- never shift down below this times the idle speed
local belowLimit = 0.97 -- shift up before the limiter cuts in

local shiftLogic -- the game's gearbox logic, holds the redline shown on the dashboard
local points     -- the game's own table, gear -> shift points
local stock      -- copy of the original values
local stockRPM

function M.init(engine)
  shiftLogic, points, stock, stockRPM = nil, nil, {}, engine.maxRPM
  local main = controller.mainController
  if not main then return end

  shiftLogic = upvalues.find(main.sendTorqueData, "controlLogicModule")
  points = upvalues.find(upvalues.find(main.vehicleActivated, "sendShiftPointDebugData"), "shiftPoints")
  if type(points) ~= "table" then
    log("W", logTag, "Shift points not found, so automatic gearboxes keep their original ones")
    points = nil
    return
  end
  for gear, values in pairs(points) do
    if type(values) == "table" then stock[gear] = shallowcopy(values) end
  end
end

function M.apply(engine, limitRPM)
  if type(shiftLogic) == "table" and shiftLogic.maxRPM then shiftLogic.maxRPM = limitRPM end
  if not points then return end

  local ratio = limitRPM / stockRPM
  local lowRatio = min(ratio, 1) -- relaxed driving only changes if the engine can't rev that high anymore
  local minDownAV = (engine.idleAV or 0) * aboveIdle
  local maxUpAV = limitRPM * math.pi / 30 * belowLimit
  for gear, original in pairs(stock) do
    local current = points[gear]
    -- Without a table the game dropped this gear's entry, and there is nothing to move.
    if type(current) == "table" and ratio == 1 then
      for key, value in pairs(original) do current[key] = value end
    elseif type(current) == "table" then
      -- A gearbox may leave out some of the four values.
      local highUp, lowUp = tonumber(original.highShiftUpAV), tonumber(original.lowShiftUpAV)
      local highDown, lowDown = tonumber(original.highShiftDownAV), tonumber(original.lowShiftDownAV)
      if highUp then current.highShiftUpAV = min(highUp * ratio, maxUpAV) end
      if lowUp then current.lowShiftUpAV = min(lowUp * lowRatio, maxUpAV) end
      if highDown then current.highShiftDownAV = max(highDown * ratio, min(highDown, minDownAV)) end
      if lowDown then current.lowShiftDownAV = max(lowDown * lowRatio, min(lowDown, minDownAV)) end
    end
  end
end

return M
