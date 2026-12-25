-- SimpleTune: finds and orders the window's tabs.
-- Every file in this folder named "*Tab.lua" is picked up automatically, so a
-- new module only has to add its file. A tab file returns a table with:
--   id           unique text
--   title        label shown on the tab
--   group        optional; the menu category it is a page of, see tabGroups.lua
--   order        position, lowest first
--   draw(state)  draws the content; state comes from bridge.getState()
--   isAvailable(state)  optional; return false to hide the tab
--   needsLive    optional; true if draw reads state.live, so the car sends live values
--   standsStill  optional; true if the page always fits the window, because a list on it
--                takes the rest of the height and scrolls by itself, see catalogTable.lua
--   isForAllCars optional; true if the page is not about the car, so that it stays scrolled
--                where it is when the player takes another car

local M = {}

local logTag = "simpleTune"
local tabFolder = "/lua/ge/extensions/simpleTune/ui/"

local tabs

local function isValid(tab)
  return type(tab) == "table" and type(tab.id) == "string" and type(tab.title) == "string"
    and type(tab.order) == "number" and type(tab.draw) == "function"
end

local function loadTabs()
  tabs = {}
  for _, path in ipairs(FS:findFiles(tabFolder, "*Tab.lua", 0, false, false)) do
    local name = path:match("([^/]+)%.lua$")
    local ok, tab = pcall(require, "simpleTune/ui/" .. name)
    if ok and isValid(tab) then
      table.insert(tabs, tab)
    else
      log("E", logTag, "Skipping tab " .. name .. ": " .. (ok and "missing id, title, order or draw" or tostring(tab)))
    end
  end
  table.sort(tabs, function(a, b)
    if a.order ~= b.order then return a.order < b.order end
    return a.id < b.id -- same order: keep the result the same however the files are listed
  end)
  log("I", logTag, "Tabs found: " .. #tabs)
end

function M.getTabs()
  if not tabs then loadTabs() end
  return tabs
end

return M
