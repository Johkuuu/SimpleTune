-- SimpleTune: small reusable ImGui building blocks shared by all tabs.

local M = {}

local im = ui_imgui
local infoCard = require("simpleTune/ui/infoCard")
local segments = require("simpleTune/ui/segments")
local slider = require("simpleTune/ui/slider")
local shapes = require("simpleTune/ui/shapes")
local theme = require("simpleTune/ui/theme")

local mutedColor = theme.colors.muted
local size = im.ImVec2(0, 0) -- reused, so that nothing is created per frame

M.unavailable = "-" -- shown in place of a number the car did not send

-- The car's numbers come as text, and one that is not a number there (NaN) is left out on
-- the way. So every number of the car can be missing: this returns value if it is a
-- number that can be shown and counted with, otherwise nil.
function M.finite(value)
  if type(value) == "number" and value == value and value ~= math.huge and value ~= -math.huge then return value end
end
local finite = M.finite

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

local peakTexts = setmetatable({}, {__mode = "k"}) -- peaks -> {power, torque, revision, text}

-- peaks: anything with power in hp and torque in Nm. The text is only made again
-- when the numbers or the units change, because this is called every frame.
function M.formatPeaks(peaks)
  if type(peaks) ~= "table" then return M.unavailable end
  local cached, units = peakTexts[peaks], simpleTune_units
  local revision, power, torque = units.revision(), finite(peaks.power), finite(peaks.torque)
  if not cached or cached.power ~= power or cached.torque ~= torque or cached.revision ~= revision then
    local text = (power and units.text("power", power) or M.unavailable) .. ", "
      .. (torque and units.text("torque", torque) or M.unavailable)
    cached = {power = power, torque = torque, revision = revision, text = text}
    peakTexts[peaks] = cached
  end
  return cached.text
end

local valueTexts = {} -- key -> {value, revision, text}

-- A value in a unit (see units.lua) as text, between prefix and suffix. key names the place
-- it is shown, so that the text is only made again when the value or a unit changes.
-- A value that is missing or not a number is shown as "-".
function M.unitText(key, kind, value, signed, prefix, suffix)
  local cached, revision = valueTexts[key], simpleTune_units.revision()
  value = finite(value)
  if not cached or cached.value ~= value or cached.revision ~= revision or cached.prefix ~= prefix or cached.suffix ~= suffix then
    cached = {value = value, revision = revision, prefix = prefix, suffix = suffix,
      text = (prefix or "") .. (value and simpleTune_units.text(kind, value, signed) or M.unavailable) .. (suffix or "")}
    valueTexts[key] = cached
  end
  return cached.text
end

-- A status message: a mark and a heading in the status color ("error" or "warning"),
-- and the text behind it in the normal color. heading may be nil.
function M.status(color, heading, message)
  local position, height = im.GetCursorScreenPos(), im.GetTextLineHeight()
  local radius = math.floor(height * 0.22)
  shapes.circle(im.GetWindowDrawList(), position.x + radius, position.y + height / 2, radius, color)
  im.SetCursorPosX(im.GetCursorPosX() + radius * 2 + 7 * theme.scale())
  im.PushTextWrapPos(0) -- wrap at the edge of the window
  if heading then
    M.boldText(heading, color)
    im.SameLine()
  end
  im.TextUnformatted(message)
  im.PopTextWrapPos()
end

function M.errorText(message)
  M.status("error", nil, message)
end

-- Wraps at the edge of the window. The text can hold part names, so it is not given to
-- a function that reads "%" as a format code.
function M.mutedText(message)
  im.PushStyleColor2(im.Col_Text, mutedColor)
  im.PushTextWrapPos(0)
  im.TextUnformatted(message)
  im.PopTextWrapPos()
  im.PopStyleColor()
end

function M.button(label, enabled)
  if not enabled then im.BeginDisabled() end
  local clicked = im.Button(label)
  if not enabled then im.EndDisabled() end
  return clicked and enabled
end

-- The one main action of a page, in the accent color.
function M.primaryButton(label, enabled)
  local colors = theme.colors
  im.PushStyleColor2(im.Col_Button, colors.accent)
  im.PushStyleColor2(im.Col_ButtonHovered, colors.accentHover)
  im.PushStyleColor2(im.Col_ButtonActive, colors.accentActive)
  im.PushStyleColor2(im.Col_Text, colors.onAccent)
  local clicked = M.button(label, enabled)
  im.PopStyleColor(4)
  return clicked
end

local comboIds = {} -- id -> "##" .. id, made once
local optionLabels = setmetatable({}, {__mode = "k"}) -- option -> {name, label}

local function getOptionLabel(option, index)
  local cached = optionLabels[option]
  if not cached or cached.name ~= option.name or cached.index ~= index then
    cached = {name = option.name, index = index, label = option.name .. "##" .. index}
    optionLabels[option] = cached
  end
  return cached.label
end

local openListFrame, closeListFrame = -10, -10 -- the last frame with an open list, and when to close it

-- Closes the list that is open, if any, when it is drawn next. Returns whether there was one.
function M.closeList()
  local frame = im.GetFrameCount()
  if frame - openListFrame > 1 then return false end
  closeListFrame = frame
  return true
end

-- options: list of {name}. Returns the option the player picked, otherwise nil.
function M.dropdown(id, options, currentName, isCurrent)
  local picked
  comboIds[id] = comboIds[id] or "##" .. id
  im.SetNextItemWidth(im.GetContentRegionAvailWidth())
  if im.BeginCombo(comboIds[id], currentName, im.ComboFlags_HeightLarge) then
    openListFrame = im.GetFrameCount()
    if openListFrame - closeListFrame <= 1 then
      closeListFrame = -10
      im.CloseCurrentPopup()
    end
    for i, option in ipairs(options) do
      local current = isCurrent(option)
      if im.Selectable1(getOptionLabel(option, i), current) then picked = option end
      if current then im.SetItemDefaultFocus() end -- opens the list at this option
    end
    im.EndCombo()
  end
  return picked
end

-- A switch with its label. Returns the new value when the player clicks it, otherwise nil.
function M.checkbox(label, value, info)
  local position, height, scale = im.GetCursorScreenPos(), im.GetFrameHeight(), theme.scale()
  local width, labelGap = height * 1.8, 8 * scale
  size.x, size.y = width + labelGap + im.CalcTextSize(label).x, height
  local clicked = im.InvisibleButton(label, size)
  shapes.toggle(position.x, position.y + scale, width, height - 2 * scale, value, im.IsItemHovered())
  shapes.text(im.GetWindowDrawList(), position.x + width + labelGap, position.y + (height - im.GetTextLineHeight()) / 2, "text", label)
  infoCard.icon(info)
  if clicked then return not value end
end

local percentTexts = {} -- percent -> "n%", made once

-- fraction goes from 0 to 1
function M.progress(message, fraction)
  im.Spacing()
  im.PushTextWrapPos(0)
  im.TextUnformatted(message)
  im.PopTextWrapPos()
  size.x, size.y = im.GetContentRegionAvailWidth(), 0
  fraction = math.min(math.max(finite(fraction) or 0, 0), 1)
  local percent = math.floor(fraction * 100)
  percentTexts[percent] = percentTexts[percent] or string.format("%d%%", percent)
  im.ProgressBar(fraction, size, percentTexts[percent])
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

M.boldText = shapes.boldText
M.choice = segments.choice
M.slider = slider.draw
M.info = infoCard.icon -- info icon behind the item drawn last, see infoCard.lua

local sliderNames = {} -- slider label -> the same as the label of a readout, made once

-- A slider for a setting whose limits come from the car. range: {min, max, stock} as the
-- car sent it, so it or any of its numbers can be missing. value: the setting, or nil for
-- the range's stock value. factor: from the setting's own unit to the one on show.
-- Returns the new value on show when the player moves the slider, otherwise nil. Without
-- all of its numbers there is no slider, only the label with "-".
function M.rangeSlider(label, value, range, factor, format, info)
  range = type(range) == "table" and range or nil
  value = finite(value) or range and finite(range.stock)
  local min, max = range and finite(range.min), range and finite(range.max)
  if value and min and max then
    return slider.draw(label, value * factor, min * factor, max * factor, format, info)
  end
  sliderNames[label] = sliderNames[label] or label:gsub("##.*", "") .. ":"
  M.labelValue(sliderNames[label], M.unavailable)
end

-- A small heading with a line to the edge of the window.
function M.section(title, info)
  im.Spacing()
  coloredText(title, mutedColor)
  infoCard.icon(info)
  shapes.sectionLine()
end

-- A label with its value in bold, for the number a tab is about.
function M.labelStrong(label, value)
  coloredText(label, mutedColor)
  im.SameLine()
  M.boldText(tostring(value))
end

return M
