-- SimpleTune: the searchable list of everything of one kind in the catalog, for example
-- all engines, with one selected row. Used by the swap pages, see swapPage.lua.

local M = {}

local ffi = require("ffi")
local im = ui_imgui
local theme = require("simpleTune/ui/theme")
local widgets = require("simpleTune/ui/widgets")

-- The list scrolls by itself below the search and the buttons, so that they stay in
-- reach. In a window too low for that it is part of the page, which then scrolls as a
-- whole. Either way only one area scrolls.
local pageFlags = bit.bor(im.TableFlags_RowBg, im.TableFlags_BordersInnerV, im.TableFlags_Resizable)
local listFlags = bit.bor(pageFlags, im.TableFlags_ScrollY)
local lowestList = 260 -- the least height the list needs to scroll by itself, at the normal UI scale

local clipper = im.ImGuiListClipper() -- reused every frame, by one list at a time
local isClipping = false -- between the clipper's Begin and its last Step

-- options: id       a text for ImGui that no other list uses
--          columns  {title, share of the width} for each column; the first one holds the
--                   entry's name and the second one the vehicle it comes from
--          makeRow  (entry) -> {tooltip, cells = the texts from the third column on}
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
  local matches, matchedFor = {}, {}
  local rows = setmetatable({}, {__mode = "k"}) -- entry -> its texts
  local rowsRevision -- the units the texts were made with

  local function isVisible(entry, search)
    if entry.isDuplicate then return false end
    if entry.isTraffic and not showTraffic then return false end
    if entry.mod and not showMods then return false end
    if search == "" then return true end
    return (entry.from .. " " .. entry.displayName .. " " .. (entry.mod or "")):lower():find(search, 1, true) ~= nil
  end

  local function findMatches(entries)
    local search = ffi.string(searchText):lower()
    local isSame = matchedFor.entries == entries and matchedFor.count == #entries
      and matchedFor.search == search and matchedFor.showTraffic == showTraffic and matchedFor.showMods == showMods
    if isSame then return matches end
    matchedFor.entries, matchedFor.count, matchedFor.search = entries, #entries, search
    matchedFor.showTraffic, matchedFor.showMods = showTraffic, showMods
    matches = {}
    for _, entry in ipairs(entries) do
      if isVisible(entry, search) then table.insert(matches, entry) end
    end
    return matches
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
  local function drawContent(entries, scrollsItself)
    if scrollsItself then im.TableSetupScrollFreeze(0, 1) end
    for _, column in ipairs(options.columns) do im.TableSetupColumn(column[1], im.TableColumnFlags_WidthStretch, column[2]) end
    im.TableHeadersRow()
    local shown = findMatches(entries)
    im.ImGuiListClipper_Begin(clipper, #shown)
    isClipping = true
    while im.ImGuiListClipper_Step(clipper) do
      for i = clipper.DisplayStart + 1, clipper.DisplayEnd do drawRow(shown[i]) end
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
    local scrollsItself = im.GetContentRegionAvail().y >= lowestList * theme.scale()
    local id = scrollsItself and options.id or options.id .. "Page"
    if not im.BeginTable(id, #options.columns, scrollsItself and listFlags or pageFlags) then return end
    local ok, err = pcall(drawContent, entries, scrollsItself)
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
