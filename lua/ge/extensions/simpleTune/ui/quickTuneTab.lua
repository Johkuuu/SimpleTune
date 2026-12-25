-- SimpleTune: Quick Tune tab. Everything here works while driving.

local M = {}

local im = ui_imgui
local warnings = require("simpleTune/ui/warnings")
local texts = require("simpleTune/ui/infoTexts").quickTune
local widgets = require("simpleTune/ui/widgets")
local theme = require("simpleTune/ui/theme")

M.id = "quickTune"
M.title = "Quick Tune"
M.group = "engine" -- the menu category, see tabGroups.lua
M.order = 30
M.needsLive = true -- reads state.live (see mainWindow.lua)

local sliderWidth = 420

local presets = {
  {name = "Stock"},
  {name = "Street +25%", power = 1.25},
  {name = "Track +60%", power = 1.6},
  {name = "Insane +150%", power = 2.5}
}

local boostNow = {} -- the "Now" readout and its text, only made again when it changes

-- ranges.power is missing if the car's torque curve could not be read. Only "Stock" is left then.
local function drawPresets(ranges)
  for i, preset in ipairs(presets) do
    if preset.power and not ranges.power then break end
    if i > 1 then im.SameLine() end
    if im.Button(preset.name) then
      if preset.power then simpleTune_tuner.change({power = preset.power}) else simpleTune_tuner.resetEngine() end
    end
  end
  widgets.info(texts.presets)
end

-- The sliders' limits come from the car, and any of its numbers can be missing: a slider
-- without its numbers is shown as "-" (widgets.rangeSlider).
local function drawPower(settings, ranges)
  local percent = widgets.rangeSlider("Power", settings.power or 1, ranges.power, 100, "%.0f %%", texts.power)
  if percent then simpleTune_tuner.change({power = math.floor(percent + 0.5) / 100}) end
end

local function drawRevLimiter(settings, ranges, stock)
  local limit = widgets.rangeSlider("Rev limit", settings.revLimit or stock.revLimit, ranges.revLimit, 1, "%.0f RPM", texts.revLimit)
  if limit then simpleTune_tuner.change({revLimit = math.floor(limit / 50 + 0.5) * 50}) end

  local drop = widgets.rangeSlider("Limiter drop", settings.revDrop, ranges.revDrop, 1, "%.0f RPM", texts.revDrop)
  if drop then simpleTune_tuner.change({revDrop = math.floor(drop / 10 + 0.5) * 10}) end
end

-- Boost is kept in psi and shown in the unit chosen on the Settings page.
local function drawBoostSlider(label, key, settings, range, info)
  local unit = simpleTune_units.get("pressure")
  local factor = unit.factor
  local value = widgets.rangeSlider(label, settings[key], range, factor, unit.format, info)
  if value then simpleTune_tuner.change({[key] = simpleTune_units.fromSlider("pressure", value, range)}) end
end

-- psi: nil while the car has not sent its boost.
local function getBoostNowText(psi)
  if not psi then return widgets.unavailable end
  local units = simpleTune_units
  local unit, revision = units.get("pressure"), units.revision()
  local shown = math.floor(psi * unit.factor / unit.step + 0.5)
  if shown ~= boostNow.shown or revision ~= boostNow.revision then
    boostNow.shown, boostNow.revision = shown, revision
    boostNow.text = string.format(unit.format, shown * unit.step)
  end
  return boostNow.text
end

local function drawBoost(settings, ranges, live)
  if not ranges.turboPSI and not ranges.superchargerPSI then return end
  widgets.section("BOOST")
  if ranges.turboPSI then drawBoostSlider("Turbo boost", "turboPSI", settings, ranges.turboPSI, texts.turbo) end
  if ranges.superchargerPSI then drawBoostSlider("Supercharger boost", "superchargerPSI", settings, ranges.superchargerPSI, texts.supercharger) end

  widgets.labelValue("Now:", getBoostNowText(widgets.finite(live and live.boost)))
  widgets.info(texts.boostNow)
end

local function drawRegen(settings, ranges)
  local percent = widgets.rangeSlider("Motor braking", settings.regen, ranges.regen, 100, "%.0f %%", texts.regen)
  if percent then simpleTune_tuner.change({regen = math.floor(percent + 0.5) / 100}) end
end

local function drawIndestructible(settings, label, info)
  local indestructible = widgets.checkbox(label, settings.indestructible, info)
  if indestructible ~= nil then simpleTune_tuner.change({indestructible = indestructible}) end
end

function M.draw(state)
  local info = state.info
  local settings, ranges = simpleTune_tuner.getSettings(), simpleTune_tuner.getRanges()
  if not settings or not ranges or not info or type(info.stock) ~= "table" then
    widgets.mutedText("Enter a vehicle with an engine or electric motors to tune it.")
    return
  end

  local isElectric = info.stock.isElectric
  widgets.labelStrong("Peak output:", widgets.formatPeaks(state.result or info.stock))
  im.SameLine()
  widgets.labelValue("  Stock:", widgets.formatPeaks(info.stock))
  if isElectric and (widgets.finite(info.stock.motorCount) or 1) > 1 then
    im.SameLine()
    widgets.labelValue("  Motors:", info.stock.motorCount)
  end
  widgets.info(texts.output)
  drawPresets(ranges)
  widgets.section("POWER")

  im.PushItemWidth(sliderWidth * theme.scale())
  drawPower(settings, ranges)
  if ranges.regen then drawRegen(settings, ranges) end
  if ranges.revLimit then drawRevLimiter(settings, ranges, info.stock) end
  drawBoost(settings, ranges, state.live)
  im.PopItemWidth()

  widgets.section("PROTECTION")
  if isElectric then
    drawIndestructible(settings, "Indestructible motors", texts.indestructibleMotors)
    warnings.drawBroken(state)
    return
  end
  drawIndestructible(settings, "Indestructible engine", texts.indestructibleEngine)
  warnings.drawBroken(state)
  warnings.drawTorque(state)
  warnings.drawRevs(state)
end

return M
