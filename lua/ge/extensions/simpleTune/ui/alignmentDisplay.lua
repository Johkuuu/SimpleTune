-- SimpleTune: how the number of a wheel alignment setting is shown.
-- Responsibility: turn a setting's value into the number and the number format of its slider
-- and back. The game gives most settings as -100 to 100 %, but some in metres: those are shown
-- in the player's unit of length.

local M = {}

local alignment = require("simpleTune/steering/alignment")

local percent = {format = "%+.0f %%", factor = 1, step = 1}
local displays = {["%"] = percent} -- the game's unit -> {format, factor, step}
local revision -- of the units the displays were made with

local function makeDisplay(unit)
  local sign = unit:sub(1, 1) == "+" and "+" or "" -- the game asks for a sign with "+m"
  if unit:sub(#sign + 1) == "m" then
    local length = simpleTune_units.get("length")
    -- One decimal more than for heights: the game moves these by a millimetre.
    return {format = "%" .. sign .. "." .. (length.decimals + 1) .. "f " .. length.label, factor = length.factor, step = length.step / 10}
  end
  return {format = "%.3f " .. unit:gsub("%%", "%%%%"), factor = 1}
end

local function getDisplay(unit)
  if revision ~= simpleTune_units.revision() then
    displays, revision = {["%"] = percent}, simpleTune_units.revision()
  end
  displays[unit] = displays[unit] or makeDisplay(unit)
  return displays[unit]
end

-- Returns the number of a value, the ends of the slider and the number format.
function M.get(setting, value)
  local display = getDisplay(setting.unit)
  return alignment.toShown(setting, value) * display.factor, setting.minShown * display.factor,
    setting.maxShown * display.factor, display.format
end

-- What the slider was dragged to, as a value of the setting. Where it shows the same number as
-- the stock value or an end of the range, it is exactly that value.
function M.fromShown(setting, shown)
  local display = getDisplay(setting.unit)
  if display.step then shown = math.floor(shown / display.step + 0.5) * display.step end
  local text = simpleTune_units.format(display.format, shown)
  for _, name in ipairs({"stock", "min", "max"}) do
    local exact = alignment.toShown(setting, setting[name]) * display.factor
    if simpleTune_units.format(display.format, exact) == text then return setting[name] end
  end
  return alignment.fromShown(setting, shown / display.factor)
end

return M
