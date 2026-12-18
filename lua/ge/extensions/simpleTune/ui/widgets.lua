-- SimpleTune: small reusable ImGui building blocks shared by all tabs.

local M = {}

local im = ui_imgui
local infoCard = require("simpleTune/ui/infoCard")
local shapes = require("simpleTune/ui/shapes")
local theme = require("simpleTune/ui/theme")

local errorColor, mutedColor = theme.colors.error, theme.colors.muted
local size = im.ImVec2(0, 0) -- reused, so that nothing is created per frame

-- Dynamic text goes through TextUnformatted, because "%" in a part name would
-- be read as a format code by the other text functions.
local function coloredText(text, color)
  im.PushStyleColor2(im.Col_Text, color)
  im.TextUnformatted(text)
  im.PopStyleColor()
end

function M.labelValue(label, value)
  coloredText(label, mutedColor)
  im.SameLine()
  im.TextUnformatted(tostring(value))
end

local peakTexts = setmetatable({}, {__mode = "k"}) -- peaks -> {power, torque, text}

-- peaks: anything with power in hp and torque in Nm. The text is only made again
-- when the numbers change, because this is called every frame.
function M.formatPeaks(peaks)
  local cached = peakTexts[peaks]
  if not cached or cached.power ~= peaks.power or cached.torque ~= peaks.torque then
    cached = {power = peaks.power, torque = peaks.torque, text = string.format("%.0f hp, %.0f Nm", peaks.power, peaks.torque)}
    peakTexts[peaks] = cached
  end
  return cached.text
end

function M.errorText(message)
  im.PushTextWrapPos(0) -- wrap at the edge of the window
  coloredText(message, errorColor)
  im.PopTextWrapPos()
end

function M.mutedText(message)
  im.PushStyleColor2(im.Col_Text, mutedColor)
  im.TextWrapped(message)
  im.PopStyleColor()
end

function M.button(label, enabled)
  if not enabled then im.BeginDisabled() end
  local clicked = im.Button(label)
  if not enabled then im.EndDisabled() end
  return clicked and enabled
end

-- A button that is lit up while its option is the chosen one.
function M.optionButton(label, isChosen)
  if isChosen then im.PushStyleColor2(im.Col_Button, theme.colors.purple) end
  local clicked = im.Button(label)
  if isChosen then im.PopStyleColor() end
  return clicked
end

local sliderValue = im.FloatPtr(0)

-- Returns the new value while the player drags, otherwise nil. Display is the
-- number format, for example "%.0f RPM". info adds an info icon behind the label.
function M.slider(label, value, minimum, maximum, display, info)
  local position, range = im.GetCursorScreenPos(), maximum - minimum
  local fraction = range > 0 and math.min(math.max((value - minimum) / range, 0), 1) or 0
  shapes.sliderTrack(position.x, position.y, im.CalcItemWidth(), im.GetFrameHeight(), fraction, 6, 12)
  im.PushStyleColor2(im.Col_FrameBg, theme.colors.clear)
  im.PushStyleColor2(im.Col_FrameBgHovered, theme.colors.clear)
  im.PushStyleColor2(im.Col_FrameBgActive, theme.colors.clear)
  im.PushStyleColor2(im.Col_SliderGrab, theme.colors.clear)
  im.PushStyleColor2(im.Col_SliderGrabActive, theme.colors.clear)
  sliderValue[0] = value
  local changed = im.SliderFloat(label, sliderValue, minimum, maximum, display)
  im.PopStyleColor(5)
  infoCard.icon(info)
  if changed then return sliderValue[0] end
end

-- options: list of {id, label}. Returns the id the player picked, otherwise nil.
function M.choice(options, currentId)
  local picked
  for i, option in ipairs(options) do
    if i > 1 then im.SameLine(0, 4) end
    if M.optionButton(option.label .. "##choice", option.id == currentId) then picked = option.id end
  end
  return picked
end

-- options: list of {name}. Returns the option the player picked, otherwise nil.
function M.dropdown(id, options, currentName, isCurrent)
  local picked
  im.SetNextItemWidth(im.GetContentRegionAvailWidth())
  if im.BeginCombo("##" .. id, currentName, im.ComboFlags_HeightLarge) then
    for i, option in ipairs(options) do
      local current = isCurrent(option)
      if im.Selectable1(option.name .. "##" .. i, current) then picked = option end
      if current then im.SetItemDefaultFocus() end -- opens the list at this option
    end
    im.EndCombo()
  end
  return picked
end

-- A switch with its label. Returns the new value when the player clicks it, otherwise nil.
function M.checkbox(label, value, info)
  local position, height = im.GetCursorScreenPos(), im.GetFrameHeight()
  local width = height * 1.8
  size.x, size.y = width + 8 + im.CalcTextSize(label).x, height
  local clicked = im.InvisibleButton(label, size)
  shapes.toggle(position.x, position.y + 1, width, height - 2, value, im.IsItemHovered())
  shapes.text(im.GetWindowDrawList(), position.x + width + 8, position.y + (height - im.GetTextLineHeight()) / 2, "text", label)
  infoCard.icon(info)
  if clicked then return not value end
end

-- fraction goes from 0 to 1
function M.progress(message, fraction)
  im.Spacing()
  im.TextWrapped(message)
  size.x, size.y = im.GetContentRegionAvailWidth(), 0
  im.ProgressBar(fraction, size, string.format("%d%%", fraction * 100))
end

-- Shows a tooltip right now, so call it only while the item is hovered. Unlike
-- im.tooltip it wraps long texts and doesn't read "%" as a format code.
function M.showTooltip(text)
  im.BeginTooltip()
  im.PushTextWrapPos(350 * theme.scale())
  im.TextUnformatted(text)
  im.PopTextWrapPos()
  im.EndTooltip()
end

M.pill = shapes.pill
M.info = infoCard.icon -- info icon behind the item drawn last, see infoCard.lua

-- A small heading with a line to the edge of the window.
function M.section(title, info)
  im.Spacing()
  coloredText(title, mutedColor)
  infoCard.icon(info)
  shapes.sectionLine()
end

-- A label with its value in a pill, for the number a tab is about.
function M.labelPill(label, value, color)
  coloredText(label, mutedColor)
  im.SameLine()
  shapes.pill(value, color or "cyan")
end

return M
