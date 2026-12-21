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
  local cached, units = peakTexts[peaks], simpleTune_units
  local revision = units.revision()
  if not cached or cached.power ~= peaks.power or cached.torque ~= peaks.torque or cached.revision ~= revision then
    local text = units.text("power", peaks.power) .. ", " .. units.text("torque", peaks.torque)
    cached = {power = peaks.power, torque = peaks.torque, revision = revision, text = text}
    peakTexts[peaks] = cached
  end
  return cached.text
end

local valueTexts = {} -- key -> {value, revision, text}

-- A value in a unit (see units.lua) as text, between prefix and suffix. key names the place
-- it is shown, so that the text is only made again when the value or a unit changes.
function M.unitText(key, kind, value, signed, prefix, suffix)
  local cached, revision = valueTexts[key], simpleTune_units.revision()
  if not cached or cached.value ~= value or cached.revision ~= revision or cached.prefix ~= prefix or cached.suffix ~= suffix then
    cached = {value = value, revision = revision, prefix = prefix, suffix = suffix,
      text = (prefix or "") .. simpleTune_units.text(kind, value, signed) .. (suffix or "")}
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

-- options: list of {name}. Returns the option the player picked, otherwise nil.
function M.dropdown(id, options, currentName, isCurrent)
  local picked
  comboIds[id] = comboIds[id] or "##" .. id
  im.SetNextItemWidth(im.GetContentRegionAvailWidth())
  if im.BeginCombo(comboIds[id], currentName, im.ComboFlags_HeightLarge) then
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
