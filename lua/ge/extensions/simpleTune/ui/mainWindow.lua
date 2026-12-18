-- SimpleTune: the main window.
-- Responsibility: open/close state and the layout: the menu on the left, the cards
-- on top and the chosen tab below them.
-- Tab content lives in the "*Tab.lua" files next to this one.

local M = {}

M.dependencies = {"ui_imgui", "simpleTune_bridge", "simpleTune_catalog", "simpleTune_parts", "simpleTune_drivetrain", "simpleTune_tires", "simpleTune_suspension", "simpleTune_steering", "simpleTune_body",
  "simpleTune_tuner", "simpleTune_tireTuner", "simpleTune_chassisTuner", "simpleTune_bodyTuner", "simpleTune_setups", "simpleTune_builds"}

local im = ui_imgui
local header = require("simpleTune/ui/header")
local infoCard = require("simpleTune/ui/infoCard")
local sidebar = require("simpleTune/ui/sidebar")
local tabRegistry = require("simpleTune/ui/tabRegistry")
local theme = require("simpleTune/ui/theme")
local widgets = require("simpleTune/ui/widgets")
local windowBounds = require("simpleTune/ui/windowBounds")

local logTag = "simpleTune"
-- At the game's normal UI scale. The sliders need the smallest width; the screen sets the largest.
local initialWidth, initialHeight, minWidth, minHeight = 900, 600, 800, 380
local initialSize, minSize, maxSize = im.ImVec2(0, 0), im.ImVec2(0, 0), im.ImVec2(4000, 4000) -- reused every frame
local fillSize = im.ImVec2(0, 0) -- the rest of the window

local windowOpen = im.BoolPtr(false)
local tabErrors = {} -- tab id -> error message, so a broken tab is logged once
local activeTabId
local shownTabs = {} -- reused every frame

local function setOpen(open)
  windowOpen[0] = open
  isHidden = false
  simpleTune_bridge.setLive(open) -- the car only sends live data while someone is looking
end

-- An open ImGui window covers the game's own menus and takes the keyboard from
-- them, so SimpleTune hides itself until the player is back in the game.
local function isGameMenuOpen()
  return core_input_bindings.getMenuActionMapEnabled() == true
end

local function toggle()
  if isGameMenuOpen() then return end
  setOpen(not windowOpen[0])
end

local function drawTab(tab, state)
  if not tabErrors[tab.id] then
    local ok, err = pcall(tab.draw, state)
    if ok then return end
    tabErrors[tab.id] = tostring(err)
    log("E", logTag, "Tab " .. tab.id .. " failed: " .. tabErrors[tab.id])
  end
  widgets.errorText("This tab ran into a problem. See the console for details.")
end

-- Fills shownTabs with the tabs that can be used now. Returns the one to draw.
local function findTabs(state)
  table.clear(shownTabs)
  local activeTab
  for _, tab in ipairs(tabRegistry.getTabs()) do
    if not tab.isAvailable or tab.isAvailable(state) then
      table.insert(shownTabs, tab)
      if tab.id == activeTabId then activeTab = tab end
    end
  end
  return activeTab or shownTabs[1]
end

local function drawContent(state)
  local activeTab = findTabs(state)
  activeTabId = sidebar.draw(shownTabs, activeTab and activeTab.id, state) or (activeTab and activeTab.id)
  im.SameLine()
  im.BeginGroup()
  header.draw(state)
  if im.BeginChild1("simpleTuneTab", fillSize, true) and activeTab then drawTab(activeTab, state) end
  im.EndChild()
  im.EndGroup()
  infoCard.draw() -- last, so that it knows which icon the mouse is on
end

local isHidden = false -- open, but out of the way of a game menu

local function onUpdate()
  if not windowOpen[0] then return end
  local hidden = isGameMenuOpen()
  if hidden ~= isHidden then
    isHidden = hidden
    simpleTune_bridge.setLive(not hidden) -- nobody is looking while a menu is open
  end
  if hidden then return end

  local scale = theme.scale()
  initialSize.x, initialSize.y = initialWidth * scale, initialHeight * scale
  minSize.x, minSize.y = minWidth * scale, minHeight * scale
  im.SetNextWindowSize(initialSize, im.Cond_FirstUseEver)
  windowBounds.beforeBegin(minSize, maxSize)
  theme.push()
  if im.Begin("SimpleTune###simpleTuneWindow", windowOpen, im.WindowFlags_NoCollapse) then
    drawContent(simpleTune_bridge.getState())
  end
  windowBounds.remember()
  im.End()
  theme.pop()

  if not windowOpen[0] then setOpen(false) end -- closed with the window's X button
end

-- The car has changed or was rebuilt, so a tab that failed gets another try.
local function onSimpleTuneEngineReady()
  if next(tabErrors) then table.clear(tabErrors) end
end

local function onSerialize()
  return {open = windowOpen[0], tab = activeTabId}
end

local function onDeserialized(data)
  if not data then return end
  activeTabId = data.tab
  if data.open then setOpen(true) end
end

M.onUpdate = onUpdate
M.onSerialize = onSerialize
M.onDeserialized = onDeserialized
M.onSimpleTuneEngineReady = onSimpleTuneEngineReady

M.onSimpleTuneToggle = toggle -- sent by the hotkey, see core/input/actions/simple_tune.json

return M
