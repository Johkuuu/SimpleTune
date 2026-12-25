-- SimpleTune: Presets tab. Saves complete builds under a name and shares them as a code.

local M = {}

local ffi = require("ffi")
local im = ui_imgui
local buildSharing = require("simpleTune/ui/buildSharing")
local buildTooltip = require("simpleTune/ui/buildTooltip")
local readiness = require("simpleTune/ui/readiness")
local texts = require("simpleTune/ui/partInfo").presetsTab
local widgets = require("simpleTune/ui/widgets")
local theme = require("simpleTune/ui/theme")

M.id = "presets"
M.title = "Presets"
M.group = "presets" -- the menu category, see tabGroups.lua
M.order = 40
M.isForAllCars = true -- the list is the same in every car (see tabRegistry.lua)

local nameLength = 48
local nameText = im.ArrayChar(nameLength)
local errorMessage
local pendingDelete -- the saved build whose Delete button waits for a second click
local lastFrame -- the frame this page was drawn in last

local function getName()
  return ffi.string(nameText):match("^%s*(.-)%s*$")
end

local function save(name, state, settings)
  local build = simpleTune_builds.getCurrent()
  local saved = build and simpleTune_setups.save(name, state.info.displayName, settings, build)
  errorMessage = not saved and "The build could not be saved. See the console for details." or nil
  pendingDelete = nil
end

local function drawSave(state, settings)
  im.SetNextItemWidth(220 * theme.scale())
  im.InputText("Name", nameText, nameLength)
  im.SameLine()
  local name = getName()
  local label = name ~= "" and simpleTune_setups.exists(name) and "Overwrite" or "Save this build"
  if widgets.primaryButton(label .. "###simpleTuneSave", name ~= "" and settings ~= nil) then save(name, state, settings) end
  widgets.info(texts.save)
  if errorMessage then widgets.errorText(errorMessage) end
end

local function getLoadHint(build, hasEngine)
  if not hasEngine and not simpleTune_builds.isForCurrentModel(build) then
    return "This car has no engine to change. Only a build saved with the same model can bring it back."
  end
  if not simpleTune_builds.fitsCurrentDrive(build) then
    return build.isElectric and "Saved with an electric car, so it only fits electric cars." or "Saved with a combustion engine, so it doesn't fit an electric car."
  end
  if build.isElectric and not simpleTune_builds.isForCurrentModel(build) then
    return "Saved with another electric car: only the tune is used. This car keeps its motors and parts."
  end
  if simpleTune_builds.isForCurrentModel(build) then return "Fits the engine, all parts and the tune. Rebuilds the car on the spot." end
  return "Saved with another car: swaps in the engine with its parts, kits and tune, and a gearbox that was swapped.\nEverything else stays as it is: drivetrain, tires, suspension, steering, weight, aero, radiator and nitrous. Rebuilds the car on the spot."
end

-- A swap of the car that didn't work, whether a build brought it or not.
local function drawFailedSwaps(info)
  if info.swap and not info.swap.applied then
    widgets.errorText("The swapped engine could not be fitted, so the car has its own one. The Engine Swap page says why.")
  end
  if info.gearboxSwap and not info.gearboxSwap.applied then
    widgets.errorText("The swapped gearbox could not be fitted, so the car has its own one. The Gearbox Swap page says why.")
  end
end

-- hasEngine: false for a car without any engine or motor, for example because a build left it out
local function drawLoadButtons(setup, hasEngine)
  if setup.build then
    local hasReported = simpleTune_bridge.getState().info ~= nil
    if widgets.button("Load", hasReported and simpleTune_builds.fitsCurrentDrive(setup.build)) then
      errorMessage = simpleTune_builds.load(setup.build, setup.settings)
    end
    -- Also on a grey button, to say why it is grey.
    if hasReported and im.IsItemHovered(im.HoveredFlags_AllowWhenDisabled) then widgets.showTooltip(getLoadHint(setup.build, hasEngine)) end
    im.SameLine()
  end
  if widgets.button("Tune only", hasEngine) then simpleTune_tuner.setQuickTune(setup.settings) end
end

local function drawDeleteButton(setup)
  local isPending = pendingDelete == setup
  if not im.Button(isPending and "Confirm###delete" or "Delete###delete") then return nil end
  pendingDelete = not isPending and setup or nil
  return isPending and setup or nil
end

-- Returns the build to delete once the player has confirmed it.
-- row: the position in the list. It tells the buttons of the rows apart, whatever
-- characters the names have.
local function drawRow(setup, hasEngine, row)
  im.PushID4(row)
  im.TableNextColumn()
  im.AlignTextToFramePadding()
  im.TextUnformatted(setup.name)
  local isHovered = im.IsItemHovered()
  im.TableNextColumn()
  im.TextUnformatted(tostring(setup.engine or "-"))
  -- The text is only made when it is shown. The plain tooltip misreads "%".
  if isHovered or im.IsItemHovered() then widgets.showTooltip(buildTooltip.get(setup)) end
  im.TableNextColumn()
  drawLoadButtons(setup, hasEngine)
  im.SameLine()
  buildSharing.drawCopyButton(setup)
  im.SameLine()
  local deleted = drawDeleteButton(setup)
  im.PopID()
  return deleted
end

-- A click on Delete is forgotten when the player looks at something else in between.
local function forgetOldClick()
  local frame = im.GetFrameCount()
  if lastFrame ~= frame - 1 then pendingDelete = nil end
  lastFrame = frame
end

function M.draw(state)
  forgetOldClick()
  if not readiness.drawCatalogStatus() then return end
  widgets.mutedText("A build is the whole car as you have set it up, saved under a name.")
  local info = state.info
  local blockReason = info and readiness.getBlockReason(info, true)
  if blockReason then widgets.mutedText(blockReason) end
  local settings = info and not blockReason and simpleTune_tuner.getSettings() or nil
  drawSave(state, settings)
  if info then drawFailedSwaps(info) end
  buildSharing.drawPaste()
  widgets.section("SAVED BUILDS", texts.list)

  local setups = simpleTune_setups.getAll()
  if #setups == 0 then
    widgets.mutedText("No saved builds yet.")
    return
  end
  if not im.BeginTable("simpleTuneSetups", 3, im.TableFlags_RowBg) then return end -- scrolls with the page
  im.TableSetupColumn("Name", im.TableColumnFlags_WidthStretch, 1)
  im.TableSetupColumn("Engine", im.TableColumnFlags_WidthStretch, 1)
  im.TableSetupColumn("", im.TableColumnFlags_WidthFixed, 302 * theme.scale())
  im.TableHeadersRow()
  local deleted
  for row, setup in ipairs(setups) do deleted = drawRow(setup, settings ~= nil, row) or deleted end
  im.EndTable()
  if deleted and not simpleTune_setups.remove(deleted) then
    errorMessage = "The build could not be deleted. See the console for details."
  end
end

return M
