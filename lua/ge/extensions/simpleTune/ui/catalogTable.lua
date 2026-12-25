-- SimpleTune: the searchable list of everything of one kind in the catalog, for example
-- all engines, with one selected row. Used by the swap pages, see swapPage.lua.

local M = {}

local ffi = require("ffi")
local im = ui_imgui
local catalogSearch = require("simpleTune/ui/catalogSearch")
local theme = require("simpleTune/ui/theme")
local widgets = require("simpleTune/ui/widgets")

-- The list takes the rest of the page and scrolls by itself, so that the search and the
-- buttons above it always stay in reach and the page itself has nothing to scroll (standsStill
-- in tabRegistry.lua). Only in a window lower than it can be made, for example one that is
-- docked to another, the list keeps a least height and the page scrolls.
local listFlags = bit.bor(im.TableFlags_RowBg, im.TableFlags_BordersInnerV, im.TableFlags_Resizable, im.TableFlags_ScrollY)
local leastHeight = 80 -- the head and more than one row, at the normal UI scale
local size = im.ImVec2(0, 0) -- reused, so that nothing is created per frame

local clipper = im.ImGuiListClipper() -- reused every frame, by one list at a time
local isClipping = false -- between the clipper's Begin and its last Step

-- options: id       a text for ImGui that no other list uses
--          columns  {title, share of the width} for each column; the first one holds the
--                   entry's name and the second one the vehicle it comes from
--          makeRow  (entry) -> {tooltip, cells = the texts from the third column on}
--          getMoreWords  (entry) -> what else the search finds it by, see catalogSearch.lua
function M.new(options)
  local list = {}
  local searchText = im.ArrayChar(64)
  local showTraffic = false
  local showMods = true -- kept in the settings, see catalog.lua
  local selected -- the chosen catalog entry
  local selectedText = "none" -- made when the choice changes, not every frame

  -- There can be hundreds of entries, so the work is done once and not every frame: the
  -- matching ones are found again only when the search changes, each row's texts are made
  -- once, and only the rows that are in view get drawn.
  local found, noneText = {}, nil -- see catalogSearch.lua
  local foundFor = {} -- what they were found for
  local isNewSearch = false -- the list has not been drawn since the text was changed
  local rows = setmetatable({}, {__mode = "k"}) -- entry -> its texts
  local rowsRevision -- the units the texts were made with

  local function updateFound(entries)
    local search = ffi.string(searchText)
    if foundFor.entries == entries and foundFor.count == #entries and foundFor.search == search
      and foundFor.showTraffic == showTraffic and foundFor.showMods == showMods then return end
    isNewSearch = isNewSearch or foundFor.search ~= search
    foundFor.entries, foundFor.count, foundFor.search = entries, #entries, search
    foundFor.showTraffic, foundFor.showMods = showTraffic, showMods
    foundFor.getMoreWords = options.getMoreWords
    found, noneText = catalogSearch.find(entries, foundFor)
  end

  local function getRow(entry)
    if simpleTune_units.revision() ~= rowsRevision then
      rowsRevision = simpleTune_units.revision()
      rows = setmetatable({}, {__mode = "k"})
    end
    local row = rows[entry]
    if not row then
      row = options.makeRow(entry)
      row.label = tostring(entry.displayName) .. "##" .. tostring(entry.id)
      if entry.mod then row.tooltip = row.tooltip .. "\nFrom the mod: " .. tostring(entry.mod) end
      rows[entry] = row
    end
    return row
  end

  local function drawRow(entry)
    local row = getRow(entry)
    im.TableNextColumn()
    if im.Selectable1(row.label, selected == entry, im.SelectableFlags_SpanAllColumns) then list.select(entry) end
    if im.IsItemHovered() then widgets.showTooltip(row.tooltip) end
    im.TableNextColumn()
    im.TextUnformatted(entry.from)
    for _, text in ipairs(row.cells) do
      im.TableNextColumn()
      im.TextUnformatted(text)
    end
  end

  -- Everything between BeginTable and EndTable. May raise an error, see draw.
  local function drawContent()
    im.TableSetupScrollFreeze(0, 1)
    if isNewSearch then
      isNewSearch = false
      im.SetScrollY(0) -- otherwise the first ones found could be out of view
    end
    for _, column in ipairs(options.columns) do im.TableSetupColumn(column[1], im.TableColumnFlags_WidthStretch, column[2]) end
    im.TableHeadersRow()
    im.ImGuiListClipper_Begin(clipper, #found)
    isClipping = true
    while im.ImGuiListClipper_Step(clipper) do
      for i = clipper.DisplayStart + 1, clipper.DisplayEnd do drawRow(found[i]) end
    end
    isClipping = false -- the last Step has closed the clipper
  end

  -- entry: from the catalog, nil for none
  function list.select(entry)
    selected = entry
    selectedText = entry and entry.displayName .. " (" .. entry.from .. ")" or "none"
  end

  function list.getSelected() return selected end
  function list.getSelectedText() return selectedText end

  -- The search and the switches. texts: search, traffic and mods, see partInfo.lua.
  function list.drawFilters(texts)
    im.SetNextItemWidth(170 * theme.scale())
    im.InputText("Search", searchText, 64)
    widgets.info(texts.search)
    im.SameLine()
    local traffic = widgets.checkbox("Traffic", showTraffic, texts.traffic)
    if traffic ~= nil then showTraffic = traffic end
    showMods = simpleTune_catalog.isShowingMods()
    if simpleTune_catalog.hasModContent() then
      im.SameLine()
      local mods = widgets.checkbox("Mods", showMods, texts.mods)
      if mods ~= nil then simpleTune_catalog.setShowingMods(mods) end
    end
  end

  -- A table that is begun has to be ended in the same frame, whatever happens in between:
  -- ImGui counts on it, and a table left open breaks the rest of the window. So an error
  -- while drawing is caught, the table and the clipper are closed, and only then is the error
  -- passed on to the window, which shows its message instead of this page.
  function list.draw(entries)
    updateFound(entries)
    if noneText then
      widgets.mutedText(noneText)
      return
    end
    size.y = math.max(im.GetContentRegionAvail().y, leastHeight * theme.scale())
    if not im.BeginTable(options.id, #options.columns, listFlags, size) then return end
    local ok, err = pcall(drawContent)
    if isClipping then
      isClipping = false
      pcall(im.ImGuiListClipper_End, clipper)
    end
    im.EndTable()
    if not ok then error(err, 0) end
  end

  return list
end

return M
