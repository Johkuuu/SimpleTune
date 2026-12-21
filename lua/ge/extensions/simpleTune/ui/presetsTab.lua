-- SimpleTune: Presets tab. Saves complete builds under a name.

local M = {}

local ffi = require("ffi")
local im = ui_imgui
local readiness = require("simpleTune/ui/readiness")
local texts = require("simpleTune/ui/partInfo").presetsTab
local widgets = require("simpleTune/ui/widgets")
local theme = require("simpleTune/ui/theme")

M.id = "presets"
M.title = "Presets"
M.group = "presets" -- the menu category, see tabGroups.lua
M.order = 40

local nameLength = 48
local nameText = im.ArrayChar(nameLength)
local errorMessage
local pendingDelete -- name waiting for a second click

local function getName()
  return ffi.string(nameText):match("^%s*(.-)%s*$")
end

local function save(name, state, settings)
  local build = simpleTune_builds.getCurrent()
  local saved = build and simpleTune_setups.save(name, state.info.displayName, settings, build)
  errorMessage = not saved and "The build could not be saved. See the console for details." or nil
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

local function describeTune(settings)
  -- "%.0f" rounds. "%d" cuts off, and 1.15 * 100 is a hair under 115.
  local text = string.format("%.0f%% power", (tonumber(settings.power) or 1) * 100)
  if tonumber(settings.revLimit) then text = text .. string.format(", %.0f RPM", settings.revLimit) end
  if tonumber(settings.regen) then text = text .. string.format(", %.0f%% motor braking", settings.regen * 100) end
  if tonumber(settings.gearing) then text = text .. string.format(", %.0f%% gearing", settings.gearing * 100) end
  if settings.indestructible then text = text .. ", indestructible" end
  if settings.exhaust == "straight" then text = text .. ", straight pipe" end
  return text
end

local function describeGrip(tires)
  return string.format("front %.0f%%, rear %.0f%%", (tonumber(tires.gripFront) or 1) * 100, (tonumber(tires.gripRear) or 1) * 100)
end

-- Stock values are not saved, so only changed ones are listed.
local function describeChassis(chassis)
  local parts = {}
  local front, rear = tonumber(chassis.stiffnessFront), tonumber(chassis.stiffnessRear)
  if front or rear then
    table.insert(parts, string.format("stiffness %.0f%% / %.0f%%", (front or 1) * 100, (rear or 1) * 100))
  end
  front, rear = tonumber(chassis.heightFront), tonumber(chassis.heightRear)
  if front or rear then
    local units = simpleTune_units
    table.insert(parts, "height " .. units.text("length", front or 0, true) .. " / " .. units.text("length", rear or 0, true))
  end
  if tonumber(chassis.brakeForce) then table.insert(parts, string.format("brakes %.0f%%", chassis.brakeForce * 100)) end
  return #parts > 0 and table.concat(parts, ", ") or "changed"
end

local function describeBody(body)
  local parts = {}
  if tonumber(body.weight) then table.insert(parts, string.format("weight %.0f%%", body.weight * 100)) end
  local front, rear = tonumber(body.downforceFront) or 0, tonumber(body.downforceRear) or 0
  if front + rear > 0 then
    table.insert(parts, "downforce " .. simpleTune_units.text("weight", front) .. " / " .. simpleTune_units.text("weight", rear))
  end
  if tonumber(body.drag) then table.insert(parts, string.format("air resistance %.0f%%", body.drag * 100)) end
  return #parts > 0 and table.concat(parts, ", ") or "changed"
end

local maxPartLines = 15 -- a build lists every part, which can be taller than the screen

local function makeTooltip(setup)
  local lines = {"Engine: " .. tostring(setup.engine or "-")}
  if setup.build then
    table.insert(lines, 1, "Saved with: " .. tostring(setup.build.vehicleName))
    local details = type(setup.build.details) == "table" and setup.build.details or {}
    for i, line in ipairs(details) do
      if i > maxPartLines then
        table.insert(lines, string.format("and %d more parts", #details - maxPartLines))
        break
      end
      table.insert(lines, tostring(line))
    end
  end
  table.insert(lines, "Tune: " .. describeTune(setup.settings))
  local tires = setup.build and setup.build.tires
  if tires and not tableIsEmpty(tires) then table.insert(lines, "Grip: " .. describeGrip(tires)) end
  local chassis = setup.build and setup.build.chassis
  if chassis and not tableIsEmpty(chassis) then table.insert(lines, "Suspension: " .. describeChassis(chassis)) end
  local alignment = setup.build and setup.build.alignment
  if alignment and not tableIsEmpty(alignment) then table.insert(lines, "Wheel alignment: changed") end
  local body = setup.build and setup.build.body
  if body and not tableIsEmpty(body) then table.insert(lines, "Weight and aero: " .. describeBody(body)) end
  return table.concat(lines, "\n")
end

-- Made once per setup and unit revision, not every frame the mouse rests on it.
local tooltips, tooltipsRevision = setmetatable({}, {__mode = "k"}), nil

local function getTooltip(setup)
  if simpleTune_units.revision() ~= tooltipsRevision then
    tooltipsRevision = simpleTune_units.revision()
    tooltips = setmetatable({}, {__mode = "k"})
  end
  tooltips[setup] = tooltips[setup] or makeTooltip(setup)
  return tooltips[setup]
end

local function getLoadHint(build)
  if not simpleTune_builds.fitsCurrentDrive(build) then
    return build.isElectric and "Saved with an electric car, so it only fits electric cars." or "Saved with a combustion engine, so it doesn't fit an electric car."
  end
  if build.isElectric and not simpleTune_builds.isForCurrentModel(build) then
    return "Saved with another electric car: only the tune is used. This car keeps its motors and parts."
  end
  if simpleTune_builds.isForCurrentModel(build) then return "Fits the engine, all parts and the tune. Rebuilds the car on the spot." end
  return "Saved with another car: swaps in the engine with its parts and tune.\nDrivetrain, tires, suspension, steering, weight, aero, radiator and nitrous stay as they are. Rebuilds the car on the spot."
end

local function drawLoadButtons(setup, canLoad)
  if setup.build then
    if widgets.button("Load", canLoad and simpleTune_builds.fitsCurrentDrive(setup.build)) then
      errorMessage = simpleTune_builds.load(setup.build, setup.settings)
    end
    if im.IsItemHovered() then widgets.showTooltip(getLoadHint(setup.build)) end
    im.SameLine()
  end
  if widgets.button("Tune only", canLoad) then simpleTune_tuner.setEngine(setup.settings) end
end

local function drawDeleteButton(setup)
  local isPending = pendingDelete == setup.name
  if not im.Button(isPending and "Confirm###delete" or "Delete###delete") then return nil end
  pendingDelete = not isPending and setup.name or nil
  return isPending and setup.name or nil
end

-- Returns the name to delete once the player has confirmed it.
-- row: the position in the list. It tells the buttons of the rows apart, whatever
-- characters the names have.
local function drawRow(setup, canLoad, row)
  im.PushID4(row)
  im.TableNextColumn()
  im.AlignTextToFramePadding()
  im.TextUnformatted(setup.name)
  local isHovered = im.IsItemHovered()
  im.TableNextColumn()
  im.TextUnformatted(tostring(setup.engine or "-"))
  -- The text is only made when it is shown. The plain tooltip misreads "%".
  if isHovered or im.IsItemHovered() then widgets.showTooltip(getTooltip(setup)) end
  im.TableNextColumn()
  drawLoadButtons(setup, canLoad)
  im.SameLine()
  local deleted = drawDeleteButton(setup)
  im.PopID()
  return deleted
end

function M.draw(state)
  if not readiness.drawCatalogStatus() then return end
  widgets.mutedText("A build is the whole car as you have set it up, saved under a name.")
  local info = state.info
  local blockReason = info and readiness.getBlockReason(info, true)
  if blockReason then widgets.mutedText(blockReason) end
  local settings = info and not blockReason and simpleTune_tuner.getSettings() or nil
  drawSave(state, settings)
  widgets.section("SAVED BUILDS", texts.list)

  local setups = simpleTune_setups.getAll()
  if #setups == 0 then
    widgets.mutedText("No saved builds yet.")
    return
  end
  if not im.BeginTable("simpleTuneSetups", 3, im.TableFlags_RowBg) then return end -- scrolls with the page
  im.TableSetupColumn("Name", im.TableColumnFlags_WidthStretch, 1)
  im.TableSetupColumn("Engine", im.TableColumnFlags_WidthStretch, 1)
  im.TableSetupColumn("", im.TableColumnFlags_WidthFixed, 235 * theme.scale())
  im.TableHeadersRow()
  local deleted
  for row, setup in ipairs(setups) do deleted = drawRow(setup, settings ~= nil, row) or deleted end
  im.EndTable()
  if deleted and not simpleTune_setups.remove(deleted) then
    errorMessage = "The build could not be deleted. See the console for details."
  end
end

return M
