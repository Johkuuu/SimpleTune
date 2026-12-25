-- SimpleTune: a page that swaps one thing of the car for one from the catalog. The engine
-- page and the gearbox page only differ in what they list and what they call.

local M = {}

local im = ui_imgui
local catalogTable = require("simpleTune/ui/catalogTable")
local readiness = require("simpleTune/ui/readiness")
local theme = require("simpleTune/ui/theme")
local widgets = require("simpleTune/ui/widgets")

local noteRoom = 340 -- the page's height from which on it shows the note, at the normal UI scale

-- options: noun            "engine", for the texts
--          list            see catalogTable.lua
--          texts           the info texts, see partInfo.lua
--          note            the muted line above the list. In a low window the list gets its room, so
--                          what it says has to be in the info texts too
--          getEntries      () -> all catalog entries
--          find            (folder, part) -> the catalog entry, nil if it is gone
--          swap, restore   (vehicleId, entry), (vehicleId)
--          getSwap         (info) -> {applied, id, name, mod}, nil if the car has its own
--          hasRequest      (vehicleId) -> true if a swap is stored, also if the car can't run with it
--          drawFitted      (info) draws more about what is fitted, may be left out
--          showsFitted     true to name what is fitted, for what the window's header doesn't show
--          getBlockReason  (info) -> why this car can't be changed, nil if it can
-- Returns the page's draw function.
function M.new(options)
  local list = catalogTable.new(options.list)
  local swapLabel = "Swap " .. options.noun
  local selectedOnId, selectedOnName -- the car the choice was made on
  local failedSwap, failedText -- the text is made once per failed swap

  local function getSwapError(swap)
    if failedSwap == swap then return failedText end
    local reason = "See the console for details."
    if swap.mod and simpleTune_catalog.has(swap.id) then
      reason = "The game could not read this " .. options.noun .. " from the mod \"" .. swap.mod .. "\". See the console for details."
    elseif swap.mod then
      reason = "Its mod \"" .. swap.mod .. "\" is not installed or not active."
    end
    failedSwap, failedText = swap, "The other " .. options.noun .. " could not be fitted, so the car has its own one. " .. reason
    return failedText
  end

  local function drawActions(state)
    local reason = options.getBlockReason(state.info)
    if reason then
      widgets.mutedText(reason)
      -- The swap itself can be why the car reports no engine, so there is a way back. Not while the
      -- car is being rebuilt: a second click on "Swap" would land on it.
      if state.info and options.hasRequest(state.vehicleId) and widgets.button("Restore original", true) then options.restore(state.vehicleId) end
      return
    end
    local swap, selected = options.getSwap(state.info), list.getSelected()
    if widgets.button(swapLabel, selected ~= nil and not (swap and swap.applied and swap.id == selected.id)) then
      options.swap(state.vehicleId, selected)
    end
    im.SameLine()
    if widgets.button("Restore original", swap ~= nil) then options.restore(state.vehicleId) end
    widgets.info(options.texts.swap)
    if swap and not swap.applied then widgets.errorText(getSwapError(swap)) end
  end

  local function drawNames(state)
    widgets.labelValue("Selected:", list.getSelectedText())
    if not state.info then return end
    if options.drawFitted then options.drawFitted(state.info) end
    if not options.showsFitted then return end
    local swap = options.getSwap(state.info)
    if swap and not swap.applied then return end -- the error below the buttons says it
    widgets.labelValue("Fitted:", swap and swap.name or "the car's own")
  end

  local function checkSelected(state)
    if not state.info then return end -- the car is being rebuilt
    local vehicleName, selected = state.info.vehicleName, list.getSelected()
    if state.vehicleId ~= selectedOnId or vehicleName ~= selectedOnName then -- a choice made on another car is not this car's
      selectedOnId, selectedOnName = state.vehicleId, vehicleName
      if selected then list.select(nil) end
    elseif selected and simpleTune_catalog.getStatus() == "ready" then -- the list is new after the mods have changed
      local current = options.find(selected.folder, selected.part)
      if current ~= selected then list.select(current) end
    end
  end

  return function(state)
    checkSelected(state)
    if not readiness.drawCatalogStatus() then return end
    local hasRoom = im.GetContentRegionAvail().y >= noteRoom * theme.scale()
    list.drawFilters(options.texts)
    if hasRoom then widgets.mutedText(options.note) end
    drawNames(state)
    drawActions(state)
    list.draw(options.getEntries())
  end
end

return M
