-- SimpleTune: the main window.
-- Responsibility: open/close state and the layout: the menu of categories on the left,
-- the cards on top and below them the pages of the chosen category.
-- Tab content lives in the "*Tab.lua" files next to this one.

local M = {}

M.dependencies = {"ui_imgui", "simpleTune_bridge", "simpleTune_catalog", "simpleTune_parts", "simpleTune_drivetrain", "simpleTune_tires", "simpleTune_suspension", "simpleTune_steering", "simpleTune_body",
  "simpleTune_tuner", "simpleTune_tireTuner", "simpleTune_chassisTuner", "simpleTune_bodyTuner", "simpleTune_setups", "simpleTune_builds", "simpleTune_boostKits", "simpleTune_units", "simpleTune_dyno", "simpleTune_ui_pinnedGauges"}

local im = ui_imgui
local closeKey = require("simpleTune/ui/closeKey")
local gameMenu = require("simpleTune/ui/gameMenu")
local header = require("simpleTune/ui/header")
local infoCard = require("simpleTune/ui/infoCard")
local scrollKeeper = require("simpleTune/ui/scrollKeeper")
local segments = require("simpleTune/ui/segments")
local sidebar = require("simpleTune/ui/sidebar")
local tabErrors = require("simpleTune/ui/tabErrors")
local tabGroups = require("simpleTune/ui/tabGroups")
local tabRegistry = require("simpleTune/ui/tabRegistry")
local theme = require("simpleTune/ui/theme")
local widgets = require("simpleTune/ui/widgets")
local windowBounds = require("simpleTune/ui/windowBounds")
local windowOrder = require("simpleTune/ui/windowOrder")

local logTag = "simpleTune"
local windowName = "SimpleTune###simpleTuneWindow"
-- At the game's normal UI scale. The sliders need the smallest width and the lists of the swap
-- pages, below their buttons, the smallest height; the screen sets the largest size.
local initialWidth, initialHeight, minWidth, minHeight = 900, 600, 800, 480
local initialSize, minSize, maxSize = im.ImVec2(0, 0), im.ImVec2(0, 0), im.ImVec2(4000, 4000) -- reused every frame
local fillSize = im.ImVec2(0, 0) -- the rest of the window
local stillFlags = bit.bor(im.WindowFlags_NoScrollbar, im.WindowFlags_NoScrollWithMouse) -- for tab.standsStill

local windowOpen = im.BoolPtr(false)
local partErrors = {} -- frame part name -> last error message, so it is logged once
local activeTabId = "quickTune" -- the page the window opens with, until the player goes to another one
local shownTabs = {} -- reused every frame
local lastPages = {} -- category id -> id of the page last looked at
local areaIds = {} -- page id -> ImGui id of the area it is drawn in

local isHidden = false -- open, but out of the way of a game menu
local pageNeedsLive = false -- the page on show uses the car's live values (tab.needsLive)

local function isOnShow()
  return windowOpen[0] and not isHidden
end

-- The car only sends live data while a page that shows it is looked at.
local function updateLive()
  simpleTune_bridge.setLive(isOnShow() and pageNeedsLive)
end

local function setOpen(open)
  windowOpen[0] = open
  isHidden = false
  updateLive()
end

local function toggle()
  if gameMenu.isOpen() then return end
  setOpen(not windowOpen[0])
end

-- Esc closes a list that is open first, and the window only after that.
local function close()
  if isOnShow() and not widgets.closeList() then setOpen(false) end
end

-- Runs one part of the window's frame (menu, header, page choice, info card). An error is
-- logged once and that part is left out for the frame, so the window's own Begin and End
-- calls always stay in step. Returns the part's result, nil after an error.
local function drawPart(name, draw, ...)
  local ok, result = pcall(draw, ...)
  if ok then
    partErrors[name] = nil
    return result
  end
  local message = tostring(result)
  if partErrors[name] ~= message then
    partErrors[name] = message
    log("E", logTag, "The window's " .. name .. " failed: " .. message)
  end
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

-- A category with several pages gets a segmented control to choose between them.
-- Returns the page the player clicked, if any.
local function drawPages(group, activeTab)
  if #group.pages < 2 then return nil end
  local pickedId = segments.choice(group.pages, activeTab and activeTab.id, "title", "panel")
  for _, page in ipairs(group.pages) do
    if page.id == pickedId then return page end
  end
end

-- The page a category opens with: the one last looked at, otherwise its first.
local function findPage(group)
  for _, page in ipairs(group.pages) do
    if page.id == lastPages[group.id] then return page end
  end
  return group.pages[1]
end

-- Every page has an area of its own, so that ImGui keeps a scroll position for each of them.
-- With one area for all, a page would open as far down as the last one was scrolled.
local function beginPage(tab)
  if not tab then return im.BeginChild1("simpleTuneTab", fillSize, true) end
  areaIds[tab.id] = areaIds[tab.id] or "simpleTuneTab " .. tab.id
  return im.BeginChild1(areaIds[tab.id], fillSize, true, tab.standsStill and stillFlags or 0)
end

-- The part right of the menu, between BeginGroup and EndGroup. May raise an error, see drawContent.
local function drawRightSide(state, activeTab, groups, group, clickedGroup)
  drawPart("header", header.draw, state)
  local clickedPage = group and drawPart("page choice", drawPages, group, activeTab)
  if group and activeTab then lastPages[group.id] = activeTab.id end
  if clickedPage then
    activeTabId = clickedPage.id
  elseif clickedGroup then
    for _, other in ipairs(groups) do
      if other.id == clickedGroup then activeTabId = findPage(other).id end
    end
  else
    activeTabId = activeTab and activeTab.id
  end
  pageNeedsLive = activeTab ~= nil and activeTab.needsLive == true
  -- Nothing between BeginChild and EndChild can raise an error: each part has its own guard.
  if beginPage(activeTab) and activeTab then
    drawPart("page", tabErrors.draw, activeTab, state)
    if not activeTab.standsStill then drawPart("scroll position", scrollKeeper.afterPage, activeTab.id) end
  end
  im.EndChild()
end

-- ImGui needs every Begin to get its End in the same frame, also when something in between
-- fails. So what is drawn inside the group runs guarded, the group is closed, and only then
-- is an error passed on to the caller's guard.
local function drawContent(state)
  local activeTab = findTabs(state)
  local groups = drawPart("menu", tabGroups.build, shownTabs) or {}
  local group = drawPart("menu", tabGroups.find, groups, activeTab)
  local clickedGroup = drawPart("menu", sidebar.draw, groups, group and group.id)
  im.SameLine()
  im.BeginGroup()
  local ok, err = pcall(drawRightSide, state, activeTab, groups, group, clickedGroup)
  im.EndGroup()
  if not ok then error(err, 0) end
  drawPart("info card", infoCard.draw) -- last, so that it knows which icon the mouse is on
end

-- The car is rebuilt once, when the player lets go of an alignment slider, not on every
-- step of a drag. That is watched here and not on the Steering page, because the page or
-- the whole window can go away in the middle of a drag (Esc, F4, a game menu), and what
-- was set would then wait until the page is opened again or get lost. A number can also be
-- typed into a slider (Ctrl and a click): it counts when the player is done with the text.
local function commitAlignment()
  if not im.IsMouseDown(0) and not im.IsAnyItemActive() then simpleTune_steering.commit() end
end

local function onUpdate()
  drawPart("alignment change", commitAlignment) -- first: also while the window is closed or hidden
  if not windowOpen[0] then
    closeKey.setListening(false)
    return
  end
  -- An open ImGui window covers the game's own menus and takes the keyboard from
  -- them, so SimpleTune hides itself until the player is back in the game.
  local hidden = gameMenu.isOpen()
  if hidden ~= isHidden then
    isHidden = hidden
    updateLive() -- nobody is looking while a menu is open
  end
  closeKey.setListening(not hidden) -- in a menu, Esc belongs to the menu
  if hidden then return end

  local scale = theme.scale()
  initialSize.x, initialSize.y = initialWidth * scale, initialHeight * scale
  minSize.x, minSize.y = minWidth * scale, minHeight * scale
  im.SetNextWindowSize(initialSize, im.Cond_FirstUseEver)
  windowBounds.beforeBegin(minSize, maxSize)
  if windowOrder.hasNewOverlay() then windowOrder.raise(windowName) end
  local state = simpleTune_bridge.getState() -- before Begin: from there to End nothing may fail unguarded
  theme.push()
  if im.Begin(windowName, windowOpen, im.WindowFlags_NoCollapse) then
    drawPart("layout", drawContent, state)
  end
  drawPart("window bounds", windowBounds.remember)
  im.End()
  theme.pop()

  if not windowOpen[0] then
    setOpen(false) -- closed with the window's X button
  else
    updateLive()
  end
end

-- Sent by the game's minimap while it draws itself, before or after our window.
local function onDrawOnMinimap()
  if windowOrder.hasMinimapComeToFront() and isOnShow() then windowOrder.raise(windowName) end
end

local function onSerialize()
  return {open = windowOpen[0], tab = activeTabId}
end

local function onDeserialized(data)
  if not data then return end
  activeTabId = data.tab or activeTabId
  if data.open then setOpen(true) end
end

local function onExtensionUnloaded()
  closeKey.setListening(false) -- otherwise Esc would stay taken from the game
  -- Nobody is looking any more. The bridge can be unloaded before this module.
  if simpleTune_bridge then pcall(simpleTune_bridge.setLive, false) end
end

M.onUpdate = onUpdate
M.onExtensionUnloaded = onExtensionUnloaded
M.onSerialize = onSerialize
M.onDeserialized = onDeserialized
M.onSimpleTuneEngineReady = tabErrors.forget

M.onDrawOnMinimap = onDrawOnMinimap

-- Sent by the hotkeys, see core/input/actions/simple_tune.json.
M.onSimpleTuneToggle = toggle
M.onSimpleTuneClose = close

return M
