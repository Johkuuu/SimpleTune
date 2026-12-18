-- SimpleTune: the look of the window.
-- Responsibility: the colors, rounding and spacing, pushed around the window so that
-- the rest of the game's ImGui windows keep their own style.

local M = {}

local im = ui_imgui

local function rgb(r, g, b, alpha)
  return im.ImVec4(r / 255, g / 255, b / 255, alpha or 1)
end

-- Dark navy panels with a pink, purple and cyan accent.
local colors = {
  background = rgb(17, 20, 39, 0.98),
  titleBar = rgb(13, 16, 32),
  panel = rgb(25, 29, 54),
  control = rgb(36, 41, 74),
  controlHover = rgb(48, 54, 96),
  controlActive = rgb(60, 66, 116),
  border = rgb(58, 64, 110, 0.6),
  stripe = rgb(255, 255, 255, 0.03),
  clear = rgb(0, 0, 0, 0),
  text = rgb(233, 236, 250),
  muted = rgb(139, 146, 184),
  onAccent = rgb(13, 16, 32), -- text on a bright pill
  pink = rgb(245, 62, 128),
  pinkLight = rgb(255, 120, 170),
  purple = rgb(124, 92, 246),
  purpleHover = rgb(124, 92, 246, 0.6),
  purpleSoft = rgb(124, 92, 246, 0.35),
  purpleFaint = rgb(124, 92, 246, 0.18),
  cyan = rgb(45, 200, 245),
  error = rgb(255, 110, 110)
}

local styleColors = {
  Text = "text", TextDisabled = "muted", WindowBg = "background", ChildBg = "panel", PopupBg = "titleBar",
  Border = "border", FrameBg = "control", FrameBgHovered = "controlHover", FrameBgActive = "controlActive",
  TitleBg = "titleBar", TitleBgActive = "titleBar", TitleBgCollapsed = "titleBar",
  ScrollbarBg = "clear", ScrollbarGrab = "control", ScrollbarGrabHovered = "controlHover", ScrollbarGrabActive = "controlActive",
  CheckMark = "cyan", SliderGrab = "pink", SliderGrabActive = "pinkLight",
  Button = "control", ButtonHovered = "purpleHover", ButtonActive = "purple",
  Header = "purpleSoft", HeaderHovered = "purpleFaint", HeaderActive = "purpleHover",
  Separator = "border", ResizeGrip = "clear", ResizeGripHovered = "purpleHover", ResizeGripActive = "purple",
  PlotHistogram = "purple", TableHeaderBg = "control", TableBorderStrong = "border", TableBorderLight = "border",
  TableRowBg = "clear", TableRowBgAlt = "stripe", TextSelectedBg = "purpleSoft", NavHighlight = "cyan"
}

-- At the game's normal UI scale. A number is a single value, a table is a horizontal
-- and a vertical one.
local styleSizes = {
  WindowRounding = 10, ChildRounding = 8, FrameRounding = 6, PopupRounding = 8, GrabRounding = 5, ScrollbarRounding = 8,
  WindowBorderSize = 0, ChildBorderSize = 0, ScrollbarSize = 11, GrabMinSize = 12,
  WindowPadding = {12, 12}, FramePadding = {9, 4}, ItemSpacing = {8, 7}, CellPadding = {6, 4}
}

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

function M.pushBoldFont()
  im.PushFont3("cairo_bold")
end

function M.pushLargeFont()
  im.PushFont3("cairo_semibold_large")
end

M.colors = colors

return M
