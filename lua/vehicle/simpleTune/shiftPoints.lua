-- SimpleTune (vehicle side): automatic shifting and the dashboard's redline.
-- Responsibility: move both along with the rev limit. The game only works them
-- out once, when the vehicle spawns. Gears with a ratio of their own need other shift points
-- too, or an automatic gearbox would shift up and down again without end.

local M = {}

local max, min = math.max, math.min
local gearing = require("simpleTune/gearing")
local upvalues = require("simpleTune/upvalues")

local logTag = "simpleTune"
local aboveIdle = 1.1  -- never shift down below this times the idle speed
local belowLimit = 0.97 -- shift up before the limiter cuts in
local belowShiftUp = 0.85 -- shift down again only below this share of the revs a shift up left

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

-- Where a gear's step to the next one has become bigger, the revs fall further on a shift
-- up. So the shift comes later, up to the rev limit. If that is not enough, the shift back
-- down moves by the same share as the revs the shift up ends on, so that the distance the
-- game keeps between the two stays. It never moves below minDownAV, or the car would stay in
-- a high gear when it stops. kind: "high" or "low", the game has points for hard and for
-- relaxed driving and picks something in between.
local function fitToStep(gear, kind, minDownAV, maxUpAV)
  local step, change = gearing.getStep(gear)
  local current, following = points[gear], points[gear + 1]
  if not step or change >= 1 or type(current) ~= "table" or type(following) ~= "table" then return end
  local upName, downName = kind .. "ShiftUpAV", kind .. "ShiftDownAV"
  local up, down = tonumber(current[upName]), tonumber(following[downName])
  if not up or up <= 0 then return end
  local newUp = max(up, min(up / change, maxUpAV))
  current[upName] = newUp
  if not down then return end
  local newDown = min(down * change * newUp / up, newUp * step * belowShiftUp)
  following[downName] = min(down, max(newDown, minDownAV))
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
  for gear in pairs(stock) do
    if type(gear) == "number" and gear > 0 then
      fitToStep(gear, "high", minDownAV, maxUpAV)
      fitToStep(gear, "low", minDownAV, maxUpAV)
    end
  end
end

return M
