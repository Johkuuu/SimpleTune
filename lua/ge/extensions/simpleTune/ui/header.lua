-- SimpleTune: the row of cards above the tab.
-- Responsibility: show which vehicle and engine are being tuned, and their output.

local M = {}

local im = ui_imgui
local shapes = require("simpleTune/ui/shapes")
local theme = require("simpleTune/ui/theme")

local cardFlags = bit.bor(im.WindowFlags_NoScrollbar, im.WindowFlags_NoScrollWithMouse)
local vehicleShare, engineShare = 0.3, 0.38 -- of the row's width, the output gets the rest
local size = im.ImVec2(0, 0) -- reused, so that nothing is created per frame
local powerText, torqueText, shownPower, shownTorque

local function getStatus(state)
  if not state.vehicleId then return "Enter a vehicle to start tuning." end
  if not state.info then return "Reading the vehicle..." end
  if not state.info.hasEngine then return "This vehicle has no engine or motor to tune." end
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
    im.PopFont()
  end
  im.EndChild()
end

-- The texts are only made again when the numbers change.
local function drawOutputCard(peaks, width, height)
  if beginCard("simpleTuneOutput", width, height) then
    drawCaption("OUTPUT")
    local power, torque = math.floor(peaks.power + 0.5), math.floor(peaks.torque + 0.5)
    if power ~= shownPower then shownPower, powerText = power, string.format("%d hp", power) end
    if torque ~= shownTorque then shownTorque, torqueText = torque, string.format("%d Nm", torque) end
    shapes.pill(powerText, "cyan")
    im.SameLine()
    shapes.pill(torqueText, "pinkLight")
  end
  im.EndChild()
end

function M.draw(state)
  local scale = theme.scale()
  local height = im.GetTextLineHeightWithSpacing() * 2 + 22 * scale
  local width = im.GetContentRegionAvailWidth()
  local status = getStatus(state)
  if status then
    drawTextCard("simpleTuneStatus", "SIMPLETUNE", status, width, height)
    return
  end

  local info = state.info
  local peaks = state.result or info.stock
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
