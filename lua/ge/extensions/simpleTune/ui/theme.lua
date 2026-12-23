-- SimpleTune: the look of the window.
-- Responsibility: the colors, rounding and spacing, pushed around the window so that
-- the rest of the game's ImGui windows keep their own style.

local M = {}

local im = ui_imgui

local function rgb(r, g, b, alpha)
  return im.ImVec4(r / 255, g / 255, b / 255, alpha or 1)
end

-- Flat dark grey surfaces and one accent color. Success, warning and error are for
-- status only, never for decoration.
local colors = {
  background = rgb(18, 19, 22, 0.98),
  titleBar = rgb(14, 15, 17),
  panel = rgb(26, 28, 32),
  panelAlt = rgb(32, 35, 40),
  control = rgb(38, 41, 47),
  controlHover = rgb(48, 52, 59),
  controlActive = rgb(58, 63, 71),
  border = rgb(255, 255, 255, 0.08),
  stripe = rgb(255, 255, 255, 0.025),
  clear = rgb(0, 0, 0, 0), -- for the parts of a widget that are drawn by hand instead
  text = rgb(236, 238, 241),
  muted = rgb(155, 161, 171),
  disabled = rgb(107, 114, 128),
  accent = rgb(255, 122, 26),
  accentHover = rgb(255, 140, 51),
  accentActive = rgb(230, 105, 15),
  accentFaint = rgb(255, 122, 26, 0.42), -- a curve to compare with, behind the one it belongs to
  textFaint = rgb(236, 238, 241, 0.36),
  onAccent = rgb(20, 20, 20), -- text on the accent color
  success = rgb(76, 195, 138),
  warning = rgb(255, 178, 36),
  error = rgb(255, 107, 107)
}

local styleColors = {
  Text = "text", TextDisabled = "disabled", WindowBg = "background", ChildBg = "panel", PopupBg = "titleBar",
  Border = "border", FrameBg = "control", FrameBgHovered = "controlHover", FrameBgActive = "controlActive",
  TitleBg = "titleBar", TitleBgActive = "titleBar", TitleBgCollapsed = "titleBar",
  ScrollbarBg = "clear", ScrollbarGrab = "control", ScrollbarGrabHovered = "controlHover", ScrollbarGrabActive = "controlActive",
  CheckMark = "accent", SliderGrab = "accent", SliderGrabActive = "accentActive",
  Button = "control", ButtonHovered = "controlHover", ButtonActive = "controlActive",
  Header = "panelAlt", HeaderHovered = "controlHover", HeaderActive = "controlActive",
  Separator = "border", ResizeGrip = "clear", ResizeGripHovered = "controlHover", ResizeGripActive = "controlActive",
  PlotHistogram = "accent", TableHeaderBg = "control", TableBorderStrong = "border", TableBorderLight = "border",
  TableRowBg = "clear", TableRowBgAlt = "stripe", TextSelectedBg = "controlActive", NavHighlight = "accent"
}

-- At the game's normal UI scale. A number is a single value, a table is a horizontal
-- and a vertical one. One rounding scale (4, 6, 8) and one spacing scale for everything.
local styleSizes = {
  WindowRounding = 8, ChildRounding = 6, FrameRounding = 4, PopupRounding = 6, GrabRounding = 4, ScrollbarRounding = 6,
  WindowBorderSize = 1, ChildBorderSize = 1, FrameBorderSize = 1, PopupBorderSize = 1, ScrollbarSize = 12, GrabMinSize = 14,
  WindowPadding = {16, 16}, FramePadding = {10, 6}, ItemSpacing = {10, 10}, CellPadding = {8, 6}
}

M.grabSize = styleSizes.GrabMinSize -- the width of a slider's handle, at the normal UI scale

local pushedColors, pushedSizes -- lists of {id, value}, made on first use
local preparedScale -- the UI scale the sizes were made for
M.u32 = {} -- color name -> packed color for the draw list functions

local function prepare(scale)
  pushedColors, pushedSizes, preparedScale = {}, {}, scale
  for name, colorName in pairs(styleColors) do
    local id = im["Col_" .. name]
    if id then table.insert(pushedColors, {id, colors[colorName]}) end
  end
  for name, size in pairs(styleSizes) do
    local id = im["StyleVar_" .. name]
    if id then
      local value = type(size) == "table" and im.ImVec2(size[1] * scale, size[2] * scale) or size * scale
      table.insert(pushedSizes, {id, value})
    end
  end
  for name, color in pairs(colors) do M.u32[name] = im.GetColorU322(color) end
end

-- Call before the window begins.
function M.push()
  local scale = M.scale()
  if scale ~= preparedScale then prepare(scale) end -- the player can change the scale in the options
  for _, entry in ipairs(pushedColors) do im.PushStyleColor2(entry[1], entry[2]) end
  for _, entry in ipairs(pushedSizes) do
    if type(entry[2]) == "number" then im.PushStyleVar1(entry[1], entry[2]) else im.PushStyleVar2(entry[1], entry[2]) end
  end
end

-- Call after the window has ended.
function M.pop()
  im.PopStyleColor(#pushedColors)
  im.PopStyleVar(#pushedSizes)
end

-- The game's scale for high resolution screens.
function M.scale()
  local scale = im.uiscale and im.uiscale[0]
  return scale and scale > 0 and scale or 1
end

local boldScale = 1.08 -- the letters of the game's bold font are a little smaller than its normal ones
M.baselineShare = 0.78 -- how far down a line of text the letters stand, for both fonts

-- scale makes the text larger than normal text. End with popBoldFont. A line of bold
-- text is higher than one of normal text, see widgets.boldText.
function M.pushBoldFont(scale)
  im.PushFont3("cairo_bold")
  im.SetWindowFontScale(boldScale * (scale or 1))
end

function M.popBoldFont()
  im.SetWindowFontScale(1)
  im.PopFont()
end

M.colors = colors

return M
