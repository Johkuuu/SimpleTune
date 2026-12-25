-- SimpleTune: what the player finds and sees on a page: the search of the two swap pages, that only
-- their list scrolls and never the buttons, and that every page has its own scroll position.
-- About 1 minute.

local catalogSearch = require("simpleTune/ui/catalogSearch")
local widgets = require("simpleTune/ui/widgets")

local usualWidth, usualHeight = 900, 600 -- what the window opens with
local leastRows = 2 -- that have to be in view, also in the smallest window

local function find(entries, search, showTraffic, showMods)
  return catalogSearch.find(entries, {search = search, showTraffic = showTraffic, showMods = showMods,
    getMoreWords = function(entry) return entry.kind end})
end

local madeUp = {
  {id = "etki/etki_engine_2.4", from = "ETK I-Series", displayName = "2.4L I6 Engine", kind = "gasoline"},
  {id = "common/etk_engine_i6_3.0", from = "Shared", displayName = "3.0L I6 Engine", kind = "diesel"},
  {id = "covet/covet_engine", from = "Ibishu Covet", displayName = "1.5L I4 Engine 100%", kind = "gasoline"},
  {id = "covet/covet_copy", from = "Ibishu Covet", displayName = "1.5L I4 Engine 100%", kind = "gasoline", isDuplicate = true},
  {id = "traffic/van", from = "Traffic", displayName = "Van Engine", isTraffic = true},
  {id = "e39/m54", from = "E39 (mod)", displayName = "M54", mod = "e39_pack"}
}

-- The rows of the list that were drawn on the last frame.
local function getRows(t)
  local rows = {}
  for _, item in ipairs(t.items("Selectable1")) do
    if not item.combo and item.isVisible then table.insert(rows, item) end
  end
  return rows
end

-- The muted texts on the page.
local function readTexts(t)
  local original, texts = widgets.mutedText, {}
  widgets.mutedText = function(text) table.insert(texts, text) original(text) end
  local ok, err = pcall(t.frames, 2)
  widgets.mutedText = original
  if not ok then error(err, 0) end
  return table.concat(texts, "\n")
end

local function typeSearch(t, text)
  t.clear("Search")
  t.type(text)
  t.equal("the search holds what was typed", t.find("Search").value, text)
end

-- Types a search, checks that each word is in every entry found, and takes it out again.
local function checkSearch(t, page, entries, search, isExpected)
  t.tab(page)
  typeSearch(t, search)
  local rows = getRows(t)
  t.check(page .. ": '" .. search .. "' finds something", #rows > 0)
  for _, row in ipairs(rows) do
    local id = row.label:match("##(.*)$")
    local entry
    for _, candidate in ipairs(entries) do entry = candidate.id == id and candidate or entry end
    t.check(page .. ": '" .. search .. "' finds only what fits", entry and isExpected(entry), row.label)
  end
  t.shot(page .. " " .. search)
  t.clear("Search")
end

-- Turns the wheel over the list and checks that nothing else moves.
local function checkOnlyListMoves(t, what, swapLabel)
  t.tab(t.page)
  local rows, area = getRows(t), t.pageArea()
  local button, last = t.find(swapLabel), rows[#rows]
  local top = button[2]
  if not t.check(what .. ": rows are in view", #rows >= leastRows, #rows) then return end
  t.note(string.format("%s: page %d high, list from %d, %d rows", what, area[4] - area[2], rows[1][2] - area[2], #rows))
  local _, scrollMax = t.pageScroll()
  t.equal(what .. ": the page can't be scrolled", scrollMax, 0)
  t.check(what .. ": the last row is inside the page", last[2] < area[4], last[2] - area[4])
  t.scroll(rows[1].label, -8)
  local moved = getRows(t)
  t.check(what .. ": the list has moved", moved[1] and moved[1].label ~= rows[1].label, moved[1] and moved[1].label)
  button = t.find(swapLabel)
  t.equal(what .. ": the button stands still", button[2], top)
  t.check(what .. ": and is in view", button.isVisible and button[2] >= area[2] and button[4] <= area[4])
  t.wheel({area[1], button[2], area[3], button[4]}, -5) -- beside the buttons
  t.equal(what .. ": also with the mouse beside it", t.find(swapLabel)[2], top)
  t.scroll(moved[1].label, 100)
end

local function checkSizes(t, what, page, swapLabel)
  t.page = page
  t.tab(page)
  t.clear("Search") -- a test before this one can have left something in it
  for _, size in ipairs({{1, 1}, {usualWidth, usualHeight}, {1000, 780}}) do
    t.windowSize(size[1], size[2])
    checkOnlyListMoves(t, string.format("%s, window %dx%d", what, size[1], size[2]), swapLabel)
    t.shot(string.format("%s %d", what, size[2]))
  end
  t.windowSize(usualWidth, usualHeight)
end

return {
  {name = "Pages: which entries a search finds", run = function(t)
    local function ids(...)
      local out = {}
      for _, entry in ipairs((find(madeUp, ...))) do table.insert(out, entry.id) end
      return table.concat(out, " ")
    end
    t.equal("no words", ids("", false, false), "etki/etki_engine_2.4 common/etk_engine_i6_3.0 covet/covet_engine")
    t.equal("only spaces", ids("  ", true, true), "etki/etki_engine_2.4 common/etk_engine_i6_3.0 covet/covet_engine traffic/van e39/m54")
    t.equal("words that don't stand together", ids("etk i6", false, false), "etki/etki_engine_2.4 common/etk_engine_i6_3.0")
    t.equal("in another order, with capital letters", ids(" I6  ETK ", false, false), "etki/etki_engine_2.4 common/etk_engine_i6_3.0")
    t.equal("a word of the kind", ids("diesel etk", false, false), "common/etk_engine_i6_3.0")
    t.equal("signs that mean something in Lua", ids("100% 1.5l", false, false), "covet/covet_engine")
    t.equal("the name of a mod", ids("e39_pack", false, true), "e39/m54")
    local function why(...) return select(2, find(madeUp, ...)) end
    t.equal("no text when something is found", why("covet", false, false), nil)
    t.equal("nothing fits", why("ETK  v12", false, false), 'Nothing here matches "etk v12". Try fewer words: an entry has to have all of them, in any order.')
    t.equal("one word that fits nothing", why("v12", false, false), 'Nothing here matches "v12". Try a shorter word, or the name of a vehicle.')
    t.equal("a switch hides it", why("m54", false, false), 'Nothing here matches "m54". Turn on Mods to see the one that is hidden.')
    t.equal("another switch", why("van", false, false), 'Nothing here matches "van". Turn on Traffic to see the one that is hidden.')
    t.equal("both", why("a", false, false) or select(2, catalogSearch.find({madeUp[5], madeUp[6]}, {search = ""})), "There is nothing to show. Turn on Traffic and Mods to see the 2 that are hidden.")
    t.equal("an empty list", select(2, catalogSearch.find({}, {search = ""})), "There is nothing to show.")
  end},
  {name = "Pages: searching with the keyboard", run = function(t)
    t.loadCatalog()
    t.spawn("covet", "turbo")
    t.windowSize(usualWidth, usualHeight)
    checkSearch(t, "engine", simpleTune_catalog.getEngines(), "etk i6", function(engine)
      local text = (engine.id .. " " .. engine.from .. " " .. engine.displayName):lower()
      return text:find("etk", 1, true) and text:find("i6", 1, true)
    end)
    checkSearch(t, "gearbox", simpleTune_catalog.getGearboxes(), "dct", function(gearbox) return gearbox.gearboxType == "dctGearbox" end)
    t.tab("engine")
    t.scroll(getRows(t)[1].label, -20)
    typeSearch(t, "engine")
    t.frames(2)
    local rows = getRows(t)
    local first = (catalogSearch.find(simpleTune_catalog.getEngines(), {search = "engine", showMods = simpleTune_catalog.isShowingMods()}))[1]
    t.equal("a new search starts at the top of the list", rows[1] and rows[1].label, first.displayName .. "##" .. first.id)
    typeSearch(t, "zzz")
    local text = readTexts(t)
    t.check("no row is left", #getRows(t) == 0)
    t.check("and the page says why", text:find('Nothing here matches "zzz"', 1, true), text)
    t.shot("engine nothing found")
    t.clear("Search")
    t.check("the list is back", #getRows(t) > 0)
  end},
  {name = "Pages: only the list scrolls", run = function(t)
    t.loadCatalog()
    t.spawn("covet", "turbo")
    checkSizes(t, "engine", "engine", "Swap engine")
    checkSizes(t, "gearbox", "gearbox", "Swap gearbox")
    local vehicleId, engine = t.state().vehicleId, t.pickEngine()
    t.rebuild("the swap", function() simpleTune_swapper.swap(vehicleId, engine) end)
    checkSizes(t, "swapped", "engine", "Swap engine")
    t.expectLog("Could not swap to")
    t.rebuild("a swap that fails", function()
      simpleTune_swapper.swap(vehicleId, {id = "none/none", folder = "none", part = "none", displayName = "None", mod = "A mod with a rather long name that is not there"})
    end)
    checkSizes(t, "failed", "engine", "Swap engine")
    t.rebuild("the own engine", function() simpleTune_swapper.restore(vehicleId) end)
    t.rebuild("a gearbox swap that fails", function()
      simpleTune_swapper.swapGearbox(vehicleId, {id = "none/none", folder = "none", part = "none", displayName = "None", mod = "A mod with a rather long name that is not there"})
    end)
    checkSizes(t, "failed gearbox", "gearbox", "Swap gearbox")
    t.rebuild("the own gearbox", function() simpleTune_swapper.restoreGearbox(vehicleId) end)
  end},
  {name = "Pages: the buttons can be reached in a window lower than it should be", run = function(t)
    -- ImGui gives a docked window any height.
    t.loadCatalog()
    t.spawn("covet", "turbo")
    local bounds = require("simpleTune/ui/windowBounds")
    local beforeBegin = bounds.beforeBegin
    bounds.beforeBegin = function() end
    local ok, err = pcall(function()
      t.windowSize(800, 320)
      local area = t.pageArea()
      t.note(string.format("page %d high", area[4] - area[2]))
      local _, scrollMax = t.pageScroll()
      t.check("the page can be scrolled", scrollMax > 0, scrollMax)
      t.wheel({area[1], area[2], area[3], area[2] + 40}, -20)
      t.frames(10)
      local button = t.find("Swap engine")
      t.check("the button comes into view", button[4] <= area[4], button[4] - area[4])
      t.shot("very low window")
    end)
    bounds.beforeBegin = beforeBegin
    t.windowSize(usualWidth, usualHeight)
    if not ok then error(err, 0) end
  end},
  {name = "Pages: every page keeps its own scroll position", run = function(t)
    t.loadCatalog()
    t.spawn("covet", "turbo")
    t.windowSize(1, 1)
    t.tab("launch")
    t.wheel(t.pageArea(), 50) -- a test before this one can have left it further down
    t.tab("parts")
    t.wheel(t.pageArea(), -4)
    t.frames(5)
    local down = t.pageScroll()
    t.check("the parts are scrolled down", down > 0, down)
    t.click("##simpleTuneSegmentLaunch & Boost")
    t.frames(3)
    t.equal("the launch page is still at its top", (t.pageScroll()), 0)
    t.check("with its main switch in view", t.find("Launch control").isVisible)
    t.shot("launch opened")
    t.wheel(t.pageArea(), -1)
    t.frames(5)
    local launchDown = t.pageScroll()
    t.check("it can be scrolled too", launchDown > 0, launchDown)
    t.click("##simpleTuneSegmentParts & Boost")
    t.frames(3)
    t.equal("the parts are where they were", (t.pageScroll()), down)
    t.rebuild("a rebuild", function()
      core_vehicle_partmgmt.setConfig(core_vehicle_manager.getVehicleData(t.state().vehicleId).config)
      t.wait("the car to be taken away", function() return not t.state().info end, 10)
      t.frames(2)
      t.equal("a page on show stays where it is", (t.pageScroll()), down)
      t.click("##simpleTuneSegmentLaunch & Boost")
    end)
    t.frames(3)
    t.near("so does one opened in the middle of a rebuild", (t.pageScroll()), launchDown, 0.01)
    t.tab("parts")
    t.sleep(1)
    t.near("and the one before it", (t.pageScroll()), down, 0.01)
    -- The live page is a single line until the car sends its first values.
    t.tab("liveData")
    t.sleep(0.5)
    t.wheel(t.pageArea(), 50)
    t.wheel(t.pageArea(), -4)
    t.frames(5)
    local liveDown = t.pageScroll()
    t.check("the live page is scrolled down", liveDown > 0, liveDown)
    t.closeWindow()
    t.sleep(0.5)
    simpleTune_ui_mainWindow.onSimpleTuneToggle()
    t.sleep(1)
    t.equal("it stays there when the window is opened again", (t.pageScroll()), liveDown)
    t.tab("settings")
    t.sleep(0.5)
    t.tab("liveData")
    t.sleep(1)
    t.equal("and after another page", (t.pageScroll()), liveDown)
    t.tab("parts")
    t.spawn("etk800", "844_250_A")
    t.frames(3)
    t.equal("another car starts the page at its top", (t.pageScroll()), 0)
    t.tab("launch")
    t.frames(3)
    t.equal("and every other page", (t.pageScroll()), 0)
    t.windowSize(usualWidth, usualHeight)
  end}
}
