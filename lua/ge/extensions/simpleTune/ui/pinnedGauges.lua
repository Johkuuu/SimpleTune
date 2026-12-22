-- SimpleTune: Live Data gauges pinned to the screen.
-- Responsibility: keep which gauges the player pinned, where and how large, and draw
-- each one in a small window of its own that stays when the main window is closed.
-- A pinned gauge is moved by dragging it and resized by its lower right corner; both
-- are saved in settings.json as "x y width height" in screen pixels.

local M = {}

M.dependencies = {"ui_imgui", "simpleTune_bridge", "simpleTune_units"}

local im = ui_imgui
local liveGauge = require("simpleTune/ui/liveGauge")
local liveGauges = require("simpleTune/ui/liveGauges")
local shapes = require("simpleTune/ui/shapes")
local theme = require("simpleTune/ui/theme")
local userSettings = require("simpleTune/userSettings")

local settingPrefix = "pin_"
local liveUser = "pins" -- see bridge.setLive
local defaultSize, smallest, largest, padding = 150, 80, 600, 8 -- at the normal UI scale
local flags = bit.bor(im.WindowFlags_NoTitleBar, im.WindowFlags_NoCollapse, im.WindowFlags_NoScrollbar,
  im.WindowFlags_NoScrollWithMouse, im.WindowFlags_NoSavedSettings, im.WindowFlags_NoFocusOnAppearing)
local background = im.ImVec4(18 / 255, 19 / 255, 22 / 255, 0.7)

local pins -- gauge key -> {x, y, width, height, windowId, closeId, needsPlacing, grabbed}
local isLive = false
local open = im.BoolPtr(true) -- the windows have no close button, so this stays true
local position, windowSize, sizeMin, sizeMax = im.ImVec2(0, 0), im.ImVec2(0, 0), im.ImVec2(0, 0), im.ImVec2(0, 0)
local buttonSize = im.ImVec2(0, 0)
local closeWidth, closeHeight = 0, nil -- the size of the "x", measured again when the text size changes
local hasMenuError = false

local function newPin(key, x, y, width, height)
  return {x = x, y = y, width = width, height = height, needsPlacing = true,
    windowId = "##simpleTunePinned" .. key, closeId = "x##simpleTuneUnpin" .. key}
end

-- Saved text is untrusted: four numbers, the size kept within limits.
local function load()
  pins = {}
  for key in pairs(liveGauges.byKey) do
    local text = userSettings.get(settingPrefix .. key)
    local x, y, width, height = (text or ""):match("^(%-?%d+) (%-?%d+) (%d+) (%d+)$")
    if x then
      local scale = theme.scale()
      local function size(value) return math.min(math.max(tonumber(value), smallest * scale), largest * scale) end
      pins[key] = newPin(key, tonumber(x), tonumber(y), size(width), size(height))
    end
  end
end

local function save(key, pin)
  userSettings.set(settingPrefix .. key, pin and string.format("%d %d %d %d", pin.x, pin.y, pin.width, pin.height) or nil)
end

function M.isPinned(key)
  if not pins then load() end
  return pins[key] ~= nil
end

-- Pins a gauge near the middle of the screen, or takes it off the screen.
function M.toggle(key)
  if not pins then load() end
  if not liveGauges.byKey[key] then return end
  if pins[key] then
    pins[key] = nil
    save(key, nil)
    return
  end
  local viewport, size = im.GetMainViewport(), defaultSize * theme.scale()
  local count = 0
  for _ in pairs(pins) do count = count + 1 end
  local step = 24 * theme.scale() -- each new pin a little lower and to the right
  local x = viewport.Pos.x + viewport.Size.x / 2 - size / 2 + count * step
  local y = viewport.Pos.y + viewport.Size.y / 3 + count * step
  pins[key] = newPin(key, math.floor(x), math.floor(y), size, size)
  save(key, pins[key])
end

-- Where the window is placed: at its saved place, pulled back onto the screen.
local function place(pin, viewport)
  local left, top = viewport.Pos.x, viewport.Pos.y
  position.x = math.max(left, math.min(pin.x, left + viewport.Size.x - pin.width))
  position.y = math.max(top, math.min(pin.y, top + viewport.Size.y - pin.height))
  windowSize.x, windowSize.y = pin.width, pin.height
  im.SetNextWindowPos(position, im.Cond_Always)
  im.SetNextWindowSize(windowSize, im.Cond_Always)
  pin.needsPlacing = false
end

-- A small x in the corner, only while the mouse is on the gauge. Returns true when it
-- is clicked. It keeps away from the edge, where the mouse would resize the window.
local function drawUnpin(pin, corner, width, scale)
  -- While the x is held down it is the active item, which would make the window count as not hovered.
  if not im.IsWindowHovered(im.HoveredFlags_AllowWhenBlockedByActiveItem) then return false end
  local side = 20 * scale
  position.x, position.y = corner.x + width - side - 8 * scale, corner.y + 8 * scale
  im.SetCursorScreenPos(position)
  buttonSize.x, buttonSize.y = side, side
  local clicked = im.InvisibleButton(pin.closeId, buttonSize)
  local color = im.IsItemHovered() and "text" or "muted"
  local height = im.GetTextLineHeight()
  if height ~= closeHeight then closeWidth, closeHeight = im.CalcTextSize("x").x, height end
  shapes.text(im.GetWindowDrawList(), position.x + (side - closeWidth) / 2, position.y + (side - height) / 2, color, "x")
  return clicked
end

-- Remembers where the player left the window, once the mouse is let go. A window that only
-- was pulled back onto a smaller screen keeps its saved place.
local function remember(key, pin, corner, size)
  local x, y, width, height = math.floor(corner.x), math.floor(corner.y), math.floor(size.x), math.floor(size.y)
  if im.IsMouseClicked(0) then
    pin.grabbed = im.IsWindowHovered(im.HoveredFlags_AllowWhenBlockedByActiveItem) and {x, y, width, height} or nil
  end
  local grabbed = pin.grabbed
  if im.IsMouseDown(0) or not grabbed then return end
  pin.grabbed = nil
  if x == grabbed[1] and y == grabbed[2] and width == grabbed[3] and height == grabbed[4] then return end
  pin.x, pin.y, pin.width, pin.height = x, y, width, height
  save(key, pin)
end

-- Inside the pin's window.
local function drawPinContent(key, pin, gauge, state, scale)
  local corner, size = im.GetWindowPos(), im.GetWindowSize()
  local inner = padding * scale
  -- The ring and the title under it, as large as the window allows.
  local titleShare = im.GetTextLineHeight() / (liveGauge.radius * scale)
  local ringRadius = math.max(math.min((size.x - inner * 2) / 2, (size.y - inner * 2) / (2 + titleShare)) * 0.94, 10)
  local textScale = ringRadius / (liveGauge.radius * scale)
  local top = corner.y + (size.y - ringRadius * (2 + titleShare)) / 2
  liveGauge.drawRing(corner.x + size.x / 2, top + ringRadius, ringRadius, textScale, liveGauges.read(gauge, state, state.live))
  local closeClicked = drawUnpin(pin, corner, size.x, scale)
  remember(key, pin, corner, size)
  if closeClicked then M.toggle(key) end
end

local function drawPin(key, pin, state, viewport)
  local gauge = liveGauges.byKey[key]
  if not liveGauges.isShown(gauge, state, state.live) then return end
  local scale = theme.scale()
  sizeMin.x, sizeMin.y = smallest * scale, smallest * scale
  sizeMax.x, sizeMax.y = largest * scale, largest * scale
  im.SetNextWindowSizeConstraints(sizeMin, sizeMax)
  im.SetNextWindowViewport(viewport.ID)
  if pin.needsPlacing then place(pin, viewport) end
  local ok, err = true, nil
  if im.Begin(pin.windowId, open, flags) then
    ok, err = pcall(drawPinContent, key, pin, gauge, state, scale)
  end
  im.End() -- also after an error, so that ImGui's window stack stays in step
  if not ok then error(err, 0) end
end

local function setLive(wanted)
  if wanted == isLive then return end
  isLive = wanted
  simpleTune_bridge.setLive(wanted, liveUser)
end

local function readMenuState()
  return core_input_bindings.getMenuActionMapEnabled() == true
end

local function isGameMenuOpen()
  local ok, isOpen = pcall(readMenuState)
  if ok then return isOpen end
  if not hasMenuError then
    hasMenuError = true
    log("W", "simpleTune", "Pinned gauges can't tell if the game's menu is open: " .. tostring(isOpen))
  end
  return false
end

local function onUpdate()
  if not pins then load() end
  local isMenuOpen = isGameMenuOpen()
  setLive(next(pins) ~= nil and not isMenuOpen) -- the car only sends live data while someone is looking
  if isMenuOpen or not next(pins) then return end

  local state, viewport = simpleTune_bridge.getState(), im.GetMainViewport()
  theme.push()
  im.PushStyleColor2(im.Col_WindowBg, background)
  for key, pin in pairs(pins) do
    local ok, err = pcall(drawPin, key, pin, state, viewport)
    if not ok then
      log("E", "simpleTune", "Pinned gauge " .. key .. " failed and was taken off the screen: " .. tostring(err))
      pins[key] = nil
    end
  end
  im.PopStyleColor()
  theme.pop()
end

M.onUpdate = onUpdate

return M
