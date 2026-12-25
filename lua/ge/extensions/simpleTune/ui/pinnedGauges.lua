-- SimpleTune: Live Data gauges pinned to the screen.
-- Responsibility: keep which gauges the player pinned, where and how large, and draw
-- each one in a small window of its own that stays when the main window is closed.
-- A pinned gauge is moved by dragging it and resized by its lower right corner; both
-- are saved in settings.json as "x y width height" in pixels, the place counted from the
-- upper left corner of the game's window. A pin that doesn't fit the game window or the
-- UI scale of the moment is shown where and as large as it fits, and its saved numbers
-- stay, so that it is back in its own place once it fits again.

local M = {}

M.dependencies = {"ui_imgui", "simpleTune_bridge", "simpleTune_units"}

local im = ui_imgui
local gameMenu = require("simpleTune/ui/gameMenu")
local liveGauge = require("simpleTune/ui/liveGauge")
local liveGauges = require("simpleTune/ui/liveGauges")
local shapes = require("simpleTune/ui/shapes")
local theme = require("simpleTune/ui/theme")
local windowOrder = require("simpleTune/ui/windowOrder")
local userSettings = require("simpleTune/userSettings")

local settingPrefix = "pin_"
local liveUser = "pins" -- see bridge.setLive
local defaultSize, smallest, largest, padding = 150, 80, 600, 8 -- at the normal UI scale
local farthest = 100000 -- no saved number is taken as larger than this
local flags = bit.bor(im.WindowFlags_NoTitleBar, im.WindowFlags_NoCollapse, im.WindowFlags_NoScrollbar,
  im.WindowFlags_NoScrollWithMouse, im.WindowFlags_NoSavedSettings, im.WindowFlags_NoFocusOnAppearing)
local background = im.ImVec4(18 / 255, 19 / 255, 22 / 255, 0.7)

local pins -- gauge key -> {x, y, width, height, windowId, closeId, needsPlacing, needsRaise, grabbed}
local screen = {} -- {x, y, width, height, scale}: the game window and UI scale the pins were last placed for
local open = im.BoolPtr(true) -- the windows have no close button, so this stays true
local position, windowSize, sizeMin, sizeMax = im.ImVec2(0, 0), im.ImVec2(0, 0), im.ImVec2(0, 0), im.ImVec2(0, 0)
local buttonSize = im.ImVec2(0, 0)
local closeWidth, closeHeight = 0, nil -- the size of the "x", measured again when the text size changes

local function newPin(key, x, y, width, height)
  return {x = x, y = y, width = width, height = height, needsPlacing = true,
    windowId = "##simpleTunePinned" .. key, closeId = "x##simpleTuneUnpin" .. key}
end

local function bound(text, lowest)
  return math.min(math.max(tonumber(text), lowest), farthest)
end

-- Saved text is untrusted: four numbers, none of them absurd. What fits the screen is
-- decided when the pin is placed, see place.
local function load()
  pins = {}
  for key in pairs(liveGauges.byKey) do
    local text = userSettings.get(settingPrefix .. key)
    local x, y, width, height = (text or ""):match("^(%-?%d+) (%-?%d+) (%d+) (%d+)$")
    if x then
      pins[key] = newPin(key, bound(x, -farthest), bound(y, -farthest), bound(width, 1), bound(height, 1))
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
  local x = viewport.Size.x / 2 - size / 2 + count * step
  local y = viewport.Size.y / 3 + count * step
  pins[key] = newPin(key, math.floor(x), math.floor(y), size, size)
  pins[key].needsRaise = true
  save(key, pins[key])
end

-- Whether the game's window or the UI scale is another than on the frame before.
local function hasScreenChanged(viewport, scale)
  local corner, size = viewport.Pos, viewport.Size
  if corner.x == screen.x and corner.y == screen.y and size.x == screen.width and size.y == screen.height
    and scale == screen.scale then
    return false
  end
  screen.x, screen.y, screen.width, screen.height, screen.scale = corner.x, corner.y, size.x, size.y, scale
  return true
end

-- Where the window is placed: at its saved place and size, pulled back into the game's
-- window and within the size limits of the UI scale. The pin's own numbers are not changed.
local function place(pin, viewport, scale)
  local width = math.max(smallest * scale, math.min(pin.width, largest * scale))
  local height = math.max(smallest * scale, math.min(pin.height, largest * scale))
  position.x = viewport.Pos.x + math.max(0, math.min(pin.x, viewport.Size.x - width))
  position.y = viewport.Pos.y + math.max(0, math.min(pin.y, viewport.Size.y - height))
  windowSize.x, windowSize.y = width, height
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
-- was pulled back into a smaller game window keeps its saved place, and one that only was
-- held within the size limits keeps its saved size: each is saved when the player changes it.
local function remember(key, pin, corner, size, viewport)
  local x, y = math.floor(corner.x - viewport.Pos.x), math.floor(corner.y - viewport.Pos.y)
  local width, height = math.floor(size.x), math.floor(size.y)
  if im.IsMouseClicked(0) then
    pin.grabbed = im.IsWindowHovered(im.HoveredFlags_AllowWhenBlockedByActiveItem) and {x, y, width, height} or nil
  end
  local grabbed = pin.grabbed
  if im.IsMouseDown(0) or not grabbed then return end
  pin.grabbed = nil
  local moved = x ~= grabbed[1] or y ~= grabbed[2]
  local resized = width ~= grabbed[3] or height ~= grabbed[4]
  if not moved and not resized then return end
  if moved then pin.x, pin.y = x, y end
  if resized then pin.width, pin.height = width, height end
  save(key, pin)
end

-- Inside the pin's window.
local function drawPinContent(key, pin, gauge, state, scale, viewport)
  local corner, size = im.GetWindowPos(), im.GetWindowSize()
  local inner = padding * scale
  -- The ring and the title under it, as large as the window allows.
  local titleShare = im.GetTextLineHeight() / (liveGauge.radius * scale)
  local ringRadius = math.max(math.min((size.x - inner * 2) / 2, (size.y - inner * 2) / (2 + titleShare)) * 0.94, 10)
  local textScale = ringRadius / (liveGauge.radius * scale)
  local top = corner.y + (size.y - ringRadius * (2 + titleShare)) / 2
  liveGauge.drawRing(corner.x + size.x / 2, top + ringRadius, ringRadius, textScale, liveGauges.read(gauge, state, state.live))
  local closeClicked = drawUnpin(pin, corner, size.x, scale)
  remember(key, pin, corner, size, viewport)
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
  if pin.needsPlacing then place(pin, viewport, scale) end
  local ok, err = true, nil
  if im.Begin(pin.windowId, open, flags) then
    if pin.needsRaise then
      -- ImGui remembers where a gauge that was pinned before stood: behind the SimpleTune window.
      windowOrder.raise(pin.windowId)
      pin.needsRaise = false
    end
    ok, err = pcall(drawPinContent, key, pin, gauge, state, scale, viewport)
  end
  im.End() -- also after an error, so that ImGui's window stack stays in step
  if not ok then error(err, 0) end
end

local function onUpdate()
  if not pins then load() end
  local isMenuOpen = gameMenu.isOpen()
  -- The car only sends live data while someone is looking. Asked on every frame, as the
  -- bridge can have dropped its users in between: it only acts on a change.
  simpleTune_bridge.setLive(next(pins) ~= nil and not isMenuOpen, liveUser)
  if isMenuOpen or not next(pins) then return end

  local state, viewport = simpleTune_bridge.getState(), im.GetMainViewport()
  if hasScreenChanged(viewport, theme.scale()) then
    -- Every pin is placed again from its saved numbers. A drag that was going on is
    -- forgotten, so that this move is not saved as the player's own.
    for _, pin in pairs(pins) do pin.needsPlacing, pin.grabbed = true, nil end
  end
  theme.push()
  im.PushStyleColor2(im.Col_WindowBg, background)
  for key, pin in pairs(pins) do
    local ok, err = pcall(drawPin, key, pin, state, viewport)
    if not ok then
      log("E", "simpleTune", "Pinned gauge " .. key .. " failed and was taken off the screen: " .. tostring(err))
      pins[key] = nil
      save(key, nil) -- or it would be back, and fail again, the next time the game is started
    end
  end
  im.PopStyleColor()
  theme.pop()
end

-- No pin is drawn any more, so they need no live values. The bridge can be unloaded
-- before this module.
local function onExtensionUnloaded()
  if simpleTune_bridge then pcall(simpleTune_bridge.setLive, false, liveUser) end
end

M.onUpdate = onUpdate
M.onExtensionUnloaded = onExtensionUnloaded

return M
