-- SimpleTune: draws a page of the window and copes with one that raises an error.
-- Responsibility: log the error once, leave the page out for a moment, then try it again.
--
-- Often the cause is gone by the next frame, for example one odd value from the car. An error in the
-- middle of a page can leave ImGui with something that was begun and never ended, so the tries are few
-- and get further apart. A page that fails every time stays out until the car is rebuilt.

local M = {}

local widgets = require("simpleTune/ui/widgets")

local logTag = "simpleTune"
local pauses = {2, 5, 15} -- seconds before each new try
local calmSeconds = 10 -- a page that has worked for this long starts with the first pause again

local failures = {} -- tab id -> {count, time, goodSince}
local logged = {} -- tab id -> the last message in the log

local function isWaiting(failure)
  local pause = pauses[failure.count]
  return pause == nil or os.time() - failure.time < pause
end

local function noteFailure(id, message)
  local failure = failures[id] or {count = 0}
  failures[id] = failure
  failure.count, failure.time, failure.goodSince = failure.count + 1, os.time(), nil
  if logged[id] == message then return end
  logged[id] = message
  log("E", logTag, "Tab " .. id .. " failed: " .. message)
end

local function noteSuccess(id, failure)
  failure.goodSince = failure.goodSince or os.time()
  if os.time() - failure.goodSince >= calmSeconds then failures[id] = nil end
end

-- tab: see tabRegistry.lua. state: from the bridge.
function M.draw(tab, state)
  local failure = failures[tab.id]
  if not failure or not isWaiting(failure) then
    local ok, err = pcall(tab.draw, state)
    if ok then
      if failure then noteSuccess(tab.id, failure) end
      return
    end
    noteFailure(tab.id, tostring(err))
  end
  if pauses[failures[tab.id].count] then
    widgets.errorText("This page ran into a problem. It is tried again in a moment.")
  else
    widgets.errorText("This page ran into a problem. See the console for details.")
  end
end

-- The car has changed or was rebuilt, so every page gets another try.
function M.forget()
  table.clear(failures)
  table.clear(logged)
end

return M
