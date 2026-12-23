-- SimpleTune: the engine's revs for something that moves with them on the screen.
-- Responsibility: turn the values the car sends about ten times a second into a steady movement.

local M = {}

local im = ui_imgui
local longestStep = 0.3 -- seconds; after a longer pause the revs are not led there slowly

local lastLive -- the car's values the movement leads to, a new table every time
local from, to, shown -- RPM
local waited, duration = 0, 0.1 -- seconds since those values came, and how long the movement to them takes

-- live: the car's live values (see bridge.lua) or nil. Call once per frame. Returns the RPM
-- to show, or nil while the car sends none or the engine stands still.
function M.get(live)
  local rpm = live and live.rpm
  if type(rpm) ~= "number" or rpm ~= rpm or rpm <= 0 then
    lastLive, shown = nil, nil
    return nil
  end
  if live ~= lastLive then
    -- As long as the car took this time, so that the movement ends when the next values come.
    duration = math.min(math.max(waited, 0.02), longestStep)
    from, to = waited < longestStep and shown or rpm, rpm
    lastLive, waited = live, 0
  end
  waited = waited + im.GetIO().DeltaTime
  shown = from + (to - from) * math.min(waited / duration, 1)
  return shown
end

return M
