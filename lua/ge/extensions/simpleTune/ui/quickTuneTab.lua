-- SimpleTune: Quick Tune tab. Everything here works while driving.

local M = {}

local im = ui_imgui
local warnings = require("simpleTune/ui/warnings")
local texts = require("simpleTune/ui/infoTexts").quickTune
local widgets = require("simpleTune/ui/widgets")

M.id = "quickTune"
M.title = "Quick Tune"
M.group = "engine" -- the menu category, see tabGroups.lua
M.order = 30

local barPerPSI = 0.0689476
local sliderWidth = 420

local presets = {
  {name = "Stock"},
  {name = "Street +25%", power = 1.25},
  {name = "Track +60%", power = 1.6},
  {name = "Insane +150%", power = 2.5}
}

local cutStyles = {
  {id = "stock", label = "Stock"},
  {id = "soft", label = "Soft"},
  {id = "hard", label = "Hard"},
  {id = "pop", label = "Pop & Bang"}
}

local boostUnits = {
  {id = "psi", label = "psi", factor = 1, display = "%.1f psi"},
  {id = "bar", label = "bar", factor = barPerPSI, display = "%.2f bar"}
}
local boostUnit = boostUnits[1]

local function drawPresets()
  for i, preset in ipairs(presets) do
    if i > 1 then im.SameLine() end
    if im.Button(preset.name) then
      if preset.power then simpleTune_tuner.change({power = preset.power}) else simpleTune_tuner.resetEngine() end
    end
  end
  widgets.info(texts.presets)
end

local function drawPower(settings, ranges)
  local percent = widgets.slider("Power", settings.power * 100, ranges.power.min * 100, ranges.power.max * 100, "%.0f %%", texts.power)
  if percent then simpleTune_tuner.change({power = math.floor(percent + 0.5) / 100}) end
end

local function drawRevLimiter(settings, ranges, stock)
  local range = ranges.revLimit
  local limit = widgets.slider("Rev limit", settings.revLimit or stock.revLimit, range.min, range.max, "%.0f RPM", texts.revLimit)
  if limit then simpleTune_tuner.change({revLimit = math.floor(limit / 50 + 0.5) * 50}) end

  im.AlignTextToFramePadding()
  widgets.mutedText("Limiter:")
  im.SameLine()
  local style = widgets.choice(cutStyles, settings.cutStyle)
  widgets.info(texts.limiter)
  if style then simpleTune_tuner.change({cutStyle = style}) end
end

local function drawBoostSlider(label, key, settings, range, info)
  local factor = boostUnit.factor
  local value = widgets.slider(label, (settings[key] or range.stock) * factor, range.min * factor, range.max * factor, boostUnit.display, info)
  if value then simpleTune_tuner.change({[key] = value / factor}) end
end

local function drawBoost(settings, ranges, live)
  if not ranges.turboPSI and not ranges.superchargerPSI then return end
  widgets.section("BOOST")
  if ranges.turboPSI then drawBoostSlider("Turbo boost", "turboPSI", settings, ranges.turboPSI, texts.turbo) end
  if ranges.superchargerPSI then drawBoostSlider("Supercharger boost", "superchargerPSI", settings, ranges.superchargerPSI, texts.supercharger) end

  local unitId = widgets.choice(boostUnits, boostUnit.id)
  for _, unit in ipairs(boostUnits) do
    if unit.id == unitId then boostUnit = unit end
  end
  im.SameLine()
  widgets.labelValue("  Now:", string.format(boostUnit.display, (live and live.boost or 0) * boostUnit.factor))
  widgets.info(texts.boostUnit)
end

local function drawRegen(settings, ranges)
  local range = ranges.regen
  local percent = widgets.slider("Motor braking", (settings.regen or range.stock) * 100, range.min * 100, range.max * 100, "%.0f %%", texts.regen)
  if percent then simpleTune_tuner.change({regen = math.floor(percent + 0.5) / 100}) end
end

local function drawIndestructible(settings, label, info)
  local indestructible = widgets.checkbox(label, settings.indestructible, info)
  if indestructible ~= nil then simpleTune_tuner.change({indestructible = indestructible}) end
end

function M.draw(state)
  local info = state.info
  local settings, ranges = simpleTune_tuner.getSettings(), simpleTune_tuner.getRanges()
  if not settings or not ranges then
    widgets.mutedText("Enter a vehicle with an engine or electric motors to tune it.")
    return
  end

  local isElectric = info.stock.isElectric
  widgets.labelStrong("Peak output:", widgets.formatPeaks(state.result or info.stock))
  im.SameLine()
  widgets.labelValue("  Stock:", widgets.formatPeaks(info.stock))
  if isElectric and info.stock.motorCount > 1 then
    im.SameLine()
    widgets.labelValue("  Motors:", info.stock.motorCount)
  end
  widgets.info(texts.output)
  drawPresets()
  widgets.section("POWER")

  im.PushItemWidth(sliderWidth * im.uiscale[0])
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
