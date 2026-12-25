-- SimpleTune (vehicle side): how much of the turbo's boost each gear gets.
-- Responsibility: the wastegate pressures of single gears. The game's turbos already know them,
-- as a few cars come with their own ones: a list of gear -> pressure, where a gear that is not
-- in it gets the highest one. A supercharger has no wastegate, so its boost can't be set.

local M = {}

local min, max = math.min, math.max
local upvalues = require("simpleTune/upvalues")

local pascalPerPSI = 6894.757

local engine
local starts -- the game's own list: gear -> pressure (Pa) at which the wastegate begins to open; nil if it can't be set
local ranges -- the game's own list: gear -> how much further it takes to open fully
local stockStarts
local highestStart, highestRange -- what the game uses for a gear that is not in the lists

-- Called again for the same engine it keeps what it has read, as the lists can be tuned by then.
function M.init(device)
  if starts and engine == device then return end
  engine, starts = device, nil
  local turbo = device.turbocharger
  if not turbo.isExisting then return end
  local update = turbo.updateGFX
  local gameStarts, gameRanges = upvalues.find(update, "wastegateStart"), upvalues.find(update, "wastegateRange")
  highestStart, highestRange = upvalues.find(update, "maxWastegateStart"), upvalues.find(update, "maxWastegateRange")
  if type(gameStarts) ~= "table" or type(gameRanges) ~= "table" or type(highestStart) ~= "number" or type(highestRange) ~= "number" then return end
  starts, ranges, stockStarts = gameStarts, gameRanges, shallowcopy(gameStarts)
end

function M.isSupported()
  return starts ~= nil
end

local function readShare(value)
  value = tonumber(value)
  return value and value == value and min(max(value, 0), 1) or 1
end

-- settings.boostGear1 and so on: 1 or nil is all of the boost. offsetPSI: how far the boost of
-- all gears has been moved from stock (see getTurboOffset in boost.lua), which the game adds to every gear.
function M.apply(settings, offsetPSI)
  if not starts then return end
  local offset = offsetPSI * pascalPerPSI
  for gear in pairs(starts) do starts[gear] = stockStarts[gear] end -- nil for a gear only we had put in
  for name, value in pairs(settings) do
    local gear = type(name) == "string" and tonumber(name:match("^boostGear(%d+)$"))
    local share = gear and readShare(value) or 1
    if share < 1 then
      local range = ranges[gear] or highestRange
      starts[gear] = share * ((stockStarts[gear] or highestStart) + range + offset) - range - offset
    end
  end
end

return M
