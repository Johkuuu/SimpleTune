-- SimpleTune: the categories of the menu.
-- Responsibility: sort the tabs into a few categories, so that everything about one
-- part of the car is found in one place. A tab names its category in "group"; its own
-- title is then the name of a page inside that category.

local M = {}

-- Titles of the categories. A tab without a known group gets a category of its own.
local titles = {engine = "Engine", drivetrain = "Drivetrain", handling = "Handling", live = "Live Data", presets = "Presets"}

local known = {} -- group id -> {id, title, pages}
local shown = {} -- reused, so that nothing is created per frame

local function getGroup(tab)
  local id = tab.group or tab.id
  if not known[id] then known[id] = {id = id, title = titles[id] or tab.title, pages = {}} end
  return known[id]
end

-- tabs: the tabs that can be used now, in their order. Returns the categories that
-- hold at least one of them, each with its tabs in "pages". The list is reused.
function M.build(tabs)
  table.clear(shown)
  for _, group in pairs(known) do table.clear(group.pages) end
  for _, tab in ipairs(tabs) do
    local group = getGroup(tab)
    if #group.pages == 0 then table.insert(shown, group) end
    table.insert(group.pages, tab)
  end
  return shown
end

-- The category a tab is in, from the list of build.
function M.find(groups, tab)
  for _, group in ipairs(groups) do
    if tab and group.id == (tab.group or tab.id) then return group end
  end
end

return M
