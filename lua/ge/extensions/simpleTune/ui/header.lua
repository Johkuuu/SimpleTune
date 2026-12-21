-- SimpleTune: the row of cards above the tab.
-- Responsibility: show which vehicle and engine are being tuned, and their output.

local M = {}

local im = ui_imgui
local shapes = require("simpleTune/ui/shapes")
local theme = require("simpleTune/ui/theme")

local cardFlags = bit.bor(im.WindowFlags_NoScrollbar, im.WindowFlags_NoScrollWithMouse)
local vehicleShare, engineShare = 0.3, 0.38 -- of the row's width, the output gets the rest
local size, cursor = im.ImVec2(0, 0), im.ImVec2(0, 0) -- reused, so that nothing is created per frame
local powerText, torqueText, shownPower, shownTorque, shownRevision
local numberScale = 1.3 -- the size of the output numbers, compared with normal text

local function getStatus(state)
  if not state.vehicleId then return "Enter a vehicle to start tuning." end
  if not state.info then return "Reading the vehicle..." end
  if not state.info.hasEngine then return "This vehicle has no engine or motor. The Handling pages still work." end
end

local function beginCard(id, width, height)
  size.x, size.y = width, height
  return im.BeginChild1(id, size, true, cardFlags)
end

local function drawCaption(caption)
  im.PushStyleColor2(im.Col_Text, theme.colors.muted)
  im.TextUnformatted(caption)
  im.PopStyleColor()
end

local function drawTextCard(id, caption, text, width, height)
  if beginCard(id, width, height) then
    drawCaption(caption)
    theme.pushBoldFont()
    im.TextUnformatted(text)
    theme.popBoldFont()
  end
  im.EndChild()
end

-- A large bold number with its unit small and muted behind it, on one baseline.
-- Returns where it ends on the screen.
local function drawNumber(number, unit)
  local position, drawList = im.GetCursorScreenPos(), im.GetWindowDrawList()
  local smallHeight = im.GetTextLineHeight()
  theme.pushBoldFont(numberScale)
  local numberSize = im.CalcTextSize(number)
  shapes.text(drawList, position.x, position.y, "text", number)
  theme.popBoldFont()
  local unitX = position.x + numberSize.x + 4 * theme.scale()
  -- Both fonts have their baseline at the same share of their height.
  shapes.text(drawList, unitX, position.y + (numberSize.y - smallHeight) * theme.baselineShare, "muted", unit)
  size.x, size.y = unitX + im.CalcTextSize(unit).x - position.x, numberSize.y
  im.Dummy(size)
  return position.x + size.x
end

-- The texts are only made again when the numbers or the units change.
local function drawOutputCard(peaks, width, height)
  if beginCard("simpleTuneOutput", width, height) then
    drawCaption("OUTPUT")
    local units = simpleTune_units
    local power = math.floor(units.toShown("power", peaks.power) + 0.5)
    local torque = math.floor(units.toShown("torque", peaks.torque) + 0.5)
    local revision = units.revision()
    if revision ~= shownRevision then shownRevision, shownPower, shownTorque = revision, nil, nil end
    if power ~= shownPower then shownPower, powerText = power, string.format("%d", power) end
    if torque ~= shownTorque then shownTorque, torqueText = torque, string.format("%d", torque) end
    local x = drawNumber(powerText, units.get("power").label)
    local top, scale = im.GetItemRectMin().y, theme.scale()
    x = x + 12 * scale
    shapes.rect(im.GetWindowDrawList(), x, top + 4 * scale, x + 1, im.GetItemRectMax().y - 2 * scale, "border", 0)
    im.SameLine(0, 0)
    cursor.x, cursor.y = x + 12 * scale, top
    im.SetCursorScreenPos(cursor)
    drawNumber(torqueText, units.get("torque").label)
  end
  im.EndChild()
end

function M.draw(state)
  local scale = theme.scale()
  local height = im.GetTextLineHeight() * (1 + numberScale) + 44 * scale
  local width = im.GetContentRegionAvailWidth()
  local status = getStatus(state)
  if status then
    drawTextCard("simpleTuneStatus", "SIMPLETUNE", status, width, height)
    return
  end

  local info = state.info
  local peaks = state.result or info.stock
  -- A figure that was "not a number" is left out on the way from the car (see simpleTuneVlua.lua).
  if peaks and (type(peaks.power) ~= "number" or type(peaks.torque) ~= "number") then peaks = nil end
  local spacing = 8 * scale
  local free = peaks and width - spacing * 2 or width - spacing
  local vehicleWidth = math.floor(free * (peaks and vehicleShare or 0.45))
  local engineWidth = math.floor(peaks and free * engineShare or free - vehicleWidth)
  drawTextCard("simpleTuneVehicle", "VEHICLE", tostring(info.vehicleName), vehicleWidth, height)
  im.SameLine(0, spacing)
  drawTextCard("simpleTuneEngine", info.deviceType == "electricMotor" and "MOTOR" or "ENGINE", tostring(info.displayName), engineWidth, height)
  if not peaks then return end
  im.SameLine(0, spacing)
  drawOutputCard(peaks, free - vehicleWidth - engineWidth, height)
end

return M
