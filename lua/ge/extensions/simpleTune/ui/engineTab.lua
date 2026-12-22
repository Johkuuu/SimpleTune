-- SimpleTune: Engine Swap tab. Lists every engine in the catalog and swaps to the chosen one.

local M = {}

local ffi = require("ffi")
local im = ui_imgui
local readiness = require("simpleTune/ui/readiness")
local theme = require("simpleTune/ui/theme")
local texts = require("simpleTune/ui/partInfo").engineTab
local widgets = require("simpleTune/ui/widgets")

M.id = "engine"
M.title = "Engine Swap"
M.group = "engine" -- the menu category, see tabGroups.lua
M.order = 10

local kwToHp = 1.34102 -- to bhp, the mod's own power unit
-- The list scrolls by itself below the search and the buttons, so that they stay in
-- reach. In a window too low for that it is part of the page, which then scrolls as a
-- whole. Either way only one area scrolls.
local pageFlags = bit.bor(im.TableFlags_RowBg, im.TableFlags_BordersInnerV, im.TableFlags_Resizable)
local listFlags = bit.bor(pageFlags, im.TableFlags_ScrollY)
local lowestList = 260 -- the least height the list needs to scroll by itself, at the normal UI scale

local searchText = im.ArrayChar(64)
local showTraffic = false
local showMods = true -- kept in the settings, see catalog.lua
local powerNote = "Power is the bare engine's, without turbo, supercharger or upgrades. Fitted with its "
  .. "intake and exhaust it makes a little less. Swapping rebuilds the car on the spot."
local selected -- the chosen catalog entry
local selectedVehicleId, selectedVehicleName -- the car it was chosen on
local selectedText = "none" -- made when the choice changes, not every frame
local clipper = im.ImGuiListClipper() -- reused every frame
local isClipping = false -- between the clipper's Begin and its last Step
local shownVehicleId, shownVehicleName -- the car the page is drawn for now

-- The list has hundreds of engines, so the work is done once and not every frame:
-- the matching engines are found again only when the search changes, each row's
-- texts are made once, and only the rows that are in view get drawn.
local matches, matchedFor = {}, {}
local rowTexts = setmetatable({}, {__mode = "k"}) -- engine -> {label, power, torque}
local rowTextsRevision -- the units the row texts were made with

local function isVisible(engine, search)
  if engine.isDuplicate then return false end
  if engine.isTraffic and not showTraffic then return false end
  if engine.mod and not showMods then return false end
  if search == "" then return true end
  return (engine.from .. " " .. engine.displayName .. " " .. (engine.mod or "")):lower():find(search, 1, true) ~= nil
end

local function findMatches(engines)
  local search = ffi.string(searchText):lower()
  local isSame = matchedFor.engines == engines and matchedFor.count == #engines
    and matchedFor.search == search and matchedFor.showTraffic == showTraffic and matchedFor.showMods == showMods
  if isSame then return matches end
  matchedFor.engines, matchedFor.count, matchedFor.search, matchedFor.showTraffic = engines, #engines, search, showTraffic
  matchedFor.showMods = showMods
  matches = {}
  for _, engine in ipairs(engines) do
    if isVisible(engine, search) then table.insert(matches, engine) end
  end
  return matches
end

-- The catalog comes from the files of other mods and from a cache on disk, so a figure can
-- be missing or be something no text can be made of. Returns nil for those.
local function finite(value)
  return type(value) == "number" and value == value and math.abs(value) ~= math.huge and value or nil
end

local function getRowTexts(engine)
  local units = simpleTune_units
  if units.revision() ~= rowTextsRevision then
    rowTextsRevision = units.revision()
    rowTexts = setmetatable({}, {__mode = "k"})
  end
  local row = rowTexts[engine]
  if not row then
    local powerKW, torque, maxRPM = finite(engine.powerKW), finite(engine.torque), finite(engine.maxRPM)
    row = {
      label = tostring(engine.displayName) .. "##" .. tostring(engine.id),
      power = powerKW and units.text("power", powerKW * kwToHp) or "-",
      torque = torque and units.text("torque", torque) or "-",
      tooltip = string.format("%s\n%s\nRedline: %s", tostring(engine.displayName), tostring(engine.vehicleName),
        maxRPM and string.format("%d RPM", math.floor(maxRPM + 0.5)) or "not known")
        .. (engine.mod and "\nFrom the mod: " .. tostring(engine.mod) or "")
    }
    rowTexts[engine] = row
  end
  return row
end

local function drawRow(engine)
  local row = getRowTexts(engine)
  im.TableNextColumn()
  if im.Selectable1(row.label, selected == engine, im.SelectableFlags_SpanAllColumns) then
    selected, selectedVehicleId, selectedVehicleName = engine, shownVehicleId, shownVehicleName
    selectedText = engine.displayName .. " (" .. engine.from .. ")"
  end
  if im.IsItemHovered() then
    widgets.showTooltip(row.tooltip)
  end
  im.TableNextColumn()
  im.TextUnformatted(engine.from)
  im.TableNextColumn()
  im.TextUnformatted(row.power)
  im.TableNextColumn()
  im.TextUnformatted(row.torque)
  im.TableNextColumn()
  im.TextUnformatted(engine.fuel or "-")
end

-- Everything between BeginTable and EndTable. May raise an error, see drawTable.
local function drawTableContent(engines, scrollsItself)
  if scrollsItself then im.TableSetupScrollFreeze(0, 1) end
  im.TableSetupColumn("Engine", im.TableColumnFlags_WidthStretch, 3)
  im.TableSetupColumn("From", im.TableColumnFlags_WidthStretch, 3)
  im.TableSetupColumn("Power", im.TableColumnFlags_WidthStretch, 1)
  im.TableSetupColumn("Torque", im.TableColumnFlags_WidthStretch, 1.1)
  im.TableSetupColumn("Fuel", im.TableColumnFlags_WidthStretch, 1.1)
  im.TableHeadersRow()
  local shown = findMatches(engines)
  im.ImGuiListClipper_Begin(clipper, #shown)
  isClipping = true
  while im.ImGuiListClipper_Step(clipper) do
    for i = clipper.DisplayStart + 1, clipper.DisplayEnd do drawRow(shown[i]) end
  end
  isClipping = false -- the last Step has closed the clipper
end

-- A table that is begun has to be ended in the same frame, whatever happens in between:
-- ImGui counts on it, and a table left open breaks the rest of the window. So an error
-- while drawing is caught, the table and the clipper are closed, and only then is the error
-- passed on to the window, which shows its message instead of this page.
local function drawTable(engines)
  local scrollsItself = im.GetContentRegionAvail().y >= lowestList * theme.scale()
  if not im.BeginTable(scrollsItself and "simpleTuneEngines" or "simpleTuneEnginesPage", 5, scrollsItself and listFlags or pageFlags) then return end
  local ok, err = pcall(drawTableContent, engines, scrollsItself)
  if isClipping then
    isClipping = false
    pcall(im.ImGuiListClipper_End, clipper)
  end
  im.EndTable()
  if not ok then error(err, 0) end
end

local failedSwap, failedText -- the text is made once per failed swap

local function getSwapError(swap)
  if failedSwap == swap then return failedText end
  local reason = "See the console for details."
  if swap.mod and simpleTune_catalog.hasEngine(swap.id) then
    reason = "The game could not read this engine from the mod \"" .. swap.mod .. "\". See the console for details."
  elseif swap.mod then
    reason = "The engine comes from the mod \"" .. swap.mod .. "\", which is not installed or not active."
  end
  failedSwap, failedText = swap, "The swap didn't work, so the original engine is fitted. " .. reason
  return failedText
end

local function drawActions(state)
  local info = state.info
  local swap = info and info.swap
  local reason = readiness.getBlockReason(info)
  if reason then
    widgets.mutedText(reason)
    return
  end

  if widgets.button("Swap engine", selected ~= nil and not (swap and swap.id == selected.id)) then
    simpleTune_swapper.swap(state.vehicleId, selected)
  end
  im.SameLine()
  if widgets.button("Restore original", swap ~= nil) then
    simpleTune_swapper.restore(state.vehicleId)
  end
  widgets.info(texts.swap)
  if swap and not swap.applied then
    widgets.errorText(getSwapError(swap))
  end
end

function M.draw(state)
  shownVehicleId, shownVehicleName = state.vehicleId, state.info and state.info.vehicleName
  -- A choice made on another car is not this car's.
  if selected and (shownVehicleId ~= selectedVehicleId or shownVehicleName ~= selectedVehicleName) then
    selected, selectedText = nil, "none"
  end
  if not readiness.drawCatalogStatus() then return end
  if selected then -- the list is new after the mods have changed
    selected = simpleTune_catalog.findEngine(selected.folder, selected.part)
    if not selected then selectedText = "none" end
  end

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
  widgets.mutedText(powerNote)
  widgets.labelValue("Selected:", selectedText)
  drawActions(state)
  drawTable(simpleTune_catalog.getEngines())
end

return M
