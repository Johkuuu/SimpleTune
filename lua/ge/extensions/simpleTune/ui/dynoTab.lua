-- SimpleTune: Dyno tab. The engine's power and torque over its revs, before and after.
-- Responsibility: let the player choose what to compare with, and show the peaks of both
-- curves. The curves come from dyno.lua, the chart is in dynoChart.lua.

local M = {}

local im = ui_imgui
local dynoChart = require("simpleTune/ui/dynoChart")
local texts = require("simpleTune/ui/infoTexts").dyno
local theme = require("simpleTune/ui/theme")
local warnings = require("simpleTune/ui/warnings")
local widgets = require("simpleTune/ui/widgets")

M.id = "dyno"
M.title = "Dyno"
M.group = "engine" -- the menu category, see tabGroups.lua
M.order = 32
M.needsLive = true -- reads state.live (see mainWindow.lua), and the run comes with it (dyno.lua)

local lowestChart, highestChart = 155, 460 -- at the normal UI scale
local keepLabel = "Keep curve"

-- What a curve can be compared with. get(state) returns the curve, or nil if there is none.
local choices = {
  {id = "original", label = "As it came", get = function(state) return simpleTune_dyno.getOriginal(state) end},
  {id = "untuned", label = "Without tune", get = function(state) return simpleTune_dyno.getUntuned(state) end},
  {id = "kept", label = "Kept curve", get = function() return simpleTune_dyno.getKept() end}
}

local chosenId = "original"
local available = {} -- the choices that have a curve now, reused every frame
local peaks = {} -- the texts of the table, see getPeaks

-- Returns the choice to compare with and its curve: the player's one while it has a curve.
local function findChoice(state)
  table.clear(available)
  local choice, curve
  for _, option in ipairs(choices) do
    local found = option.get(state)
    if found then
      table.insert(available, option)
      if not choice or option.id == chosenId then choice, curve = option, found end
    end
  end
  return choice, curve
end

local function drawChoices(state, choice)
  if choice then
    im.AlignTextToFramePadding()
    im.TextUnformatted("Before:")
    im.SameLine()
    chosenId = widgets.choice(available, choice.id) or chosenId
    widgets.info(texts.compare)
    im.SameLine()
  end
  local buttonWidth = im.CalcTextSize(keepLabel).x + 42 * theme.scale() -- with its info icon
  if choice and im.GetContentRegionAvailWidth() < buttonWidth then im.NewLine() end
  if widgets.button(keepLabel, true) then
    simpleTune_dyno.keep(state)
    chosenId = "kept"
  end
  widgets.info(texts.keep)
end

local function describePeak(kind, value, rpm)
  return string.format("%s at %.0f RPM", simpleTune_units.text(kind, value), rpm)
end

local function describeChange(kind, now, before)
  return string.format("%s (%+.0f %%)", simpleTune_units.text(kind, now - before, true), (now / before - 1) * 100)
end

local function makeRow(title, kind, now, before, key)
  local row = {title, describePeak(kind, now[key], now[key .. "RPM"])}
  if before then
    row[3] = describePeak(kind, before[key], before[key .. "RPM"])
    row[4] = describeChange(kind, now[key], before[key])
  end
  return row
end

-- The rows of the table, only made again when a curve or a unit changes.
local function getPeaks(now, before)
  local revision = simpleTune_units.revision()
  if peaks.now ~= now or peaks.before ~= before or peaks.revision ~= revision then
    peaks = {now = now, before = before, revision = revision,
      {"Peak", "Now (bright)", before and "Before (faint)", before and "Change"},
      makeRow("Power", "power", now, before, "peakPower"),
      makeRow("Torque", "torque", now, before, "peakTorque")}
    if before and before.name ~= now.name then table.insert(peaks, {"Engine", now.name, before.name, ""}) end
  end
  return peaks
end

local function drawPeaks(now, before)
  local columns = before and 4 or 2
  if not im.BeginTable("simpleTuneDynoPeaks", columns, im.TableFlags_RowBg) then return end
  im.TableSetupColumn("What", im.TableColumnFlags_WidthStretch, 1)
  for _ = 2, columns do im.TableSetupColumn("Value", im.TableColumnFlags_WidthStretch, 2) end
  for i, row in ipairs(getPeaks(now, before)) do
    for column = 1, columns do
      im.TableNextColumn()
      im.PushStyleColor2(im.Col_Text, (i == 1 or column == 1) and theme.colors.muted or theme.colors.text)
      im.PushTextWrapPos(0) -- names of engines can be long
      im.TextUnformatted(row[column])
      im.PopTextWrapPos()
      im.PopStyleColor()
    end
  end
  im.EndTable()
end

-- The chart takes what the page has left above the table. rows: those of the table.
local function getChartHeight(rows)
  local scale = theme.scale()
  local rowHeight = im.GetTextLineHeight() + 12 * scale
  local below = im.GetTextLineHeight() + 28 * scale + rows * rowHeight
  return math.max(math.min(im.GetContentRegionAvail().y - below, highestChart * scale), lowestChart * scale)
end

function M.draw(state)
  local info = state.info
  if not info or not info.hasEngine then
    widgets.mutedText("Enter a vehicle with an engine or electric motors to see its curves.")
    return
  end
  local now = simpleTune_dyno.getNow(state)
  if not now then
    widgets.mutedText("The game has no torque curve for this vehicle's engine.")
    return
  end

  local choice, before = findChoice(state)
  drawChoices(state, choice)
  warnings.drawBroken(state)
  local rpm = widgets.finite(state.live and state.live.rpm)
  dynoChart.draw(now, before, simpleTune_dyno.getRun(state), rpm, getChartHeight(#getPeaks(now, before)), texts.chart)
  drawPeaks(now, before)
end

return M
