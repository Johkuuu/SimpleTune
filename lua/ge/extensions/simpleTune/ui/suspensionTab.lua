-- SimpleTune: Suspension & Brakes tab. Sliders that work while driving, presets, and
-- one dropdown per suspension or brake part.

local M = {}

local im = ui_imgui
local settingSliders = require("simpleTune/ui/settingSliders")
local slotTable = require("simpleTune/ui/slotTable")
local infoTexts = require("simpleTune/ui/infoTexts")
local partInfo = require("simpleTune/ui/partInfo").suspension
local widgets = require("simpleTune/ui/widgets")

M.id = "suspension"
M.title = "Suspension & Brakes"
M.group = "handling" -- the menu category, see tabGroups.lua
M.order = 28

local texts, common = infoTexts.suspension, infoTexts.common

-- {front, rear} for each setting. Brakes stay as they are, unless a preset names them.
local presets = {
  {label = "Comfort", stiffness = {0.8, 0.8}, damping = {0.8, 0.8}, antiRoll = {0.8, 0.8}, height = {0, 0}},
  {label = "Sport", stiffness = {1.3, 1.3}, damping = {1.3, 1.3}, antiRoll = {1.3, 1.3}, height = {-0.02, -0.02}},
  {label = "Track", stiffness = {1.8, 1.8}, damping = {1.6, 1.6}, antiRoll = {1.8, 1.8}, height = {-0.04, -0.04}},
  -- A stiff, flat front that answers the steering at once, and a softer rear with a
  -- weak sway bar, so both rear wheels keep pushing the car forward while they slide.
  -- The handbrake is strong enough to lock the rear wheels at any speed.
  {label = "Drift", stiffness = {1.6, 1.2}, damping = {1.5, 1.2}, antiRoll = {1.6, 0.5}, height = {-0.03, -0.03},
    brakes = {handbrake = 2.5}},
  {label = "Off-road", stiffness = {1, 1}, damping = {1.2, 1.2}, antiRoll = {0.4, 0.4}, height = {0.06, 0.06}}
}

local function drawPresets()
  widgets.section("SETUP")
  im.AlignTextToFramePadding()
  widgets.mutedText("Presets:")
  for _, preset in ipairs(presets) do
    im.SameLine()
    if im.Button(preset.label .. "##chassisPreset") then
      local changes = shallowcopy(preset.brakes or {})
      for _, name in ipairs({"stiffness", "damping", "antiRoll", "height"}) do
        changes[name .. "Front"], changes[name .. "Rear"] = preset[name][1], preset[name][2]
      end
      simpleTune_chassisTuner.change(changes)
    end
  end
  im.SameLine()
  if widgets.button("Stock##chassisPreset", not tableIsEmpty(simpleTune_chassisTuner.getSettings())) then
    simpleTune_chassisTuner.reset()
  end
  widgets.info(texts.presets)
end

-- The sliders, made once. See settingSliders.lua.
local percent = "%.0f %%"
local heightDisplay = {unit = "length", signed = true}
local sliders = {
  brakeForce = {name = "brakeForce", label = "Brake force", display = percent, scale = 100, info = texts.brakeForce},
  brakeBias = {name = "brakeBias", label = "Brake balance", display = "%.0f %% front", scale = 100,
    info = texts.brakeBias},
  handbrake = {name = "handbrake", label = "Handbrake", display = percent, scale = 100, info = texts.handbrake}
}

local function drawSliders(ranges)
  local tuner = simpleTune_chassisTuner
  settingSliders.drawAxleRow(tuner, ranges, "stiffness", "stiffness", percent, texts.stiffness, 100)
  settingSliders.drawAxleRow(tuner, ranges, "damping", "damping", percent, texts.damping, 100)
  settingSliders.drawAxleRow(tuner, ranges, "antiRoll", "sway bar", percent, texts.antiRoll, 100)
  settingSliders.drawAxleRow(tuner, ranges, "height", "height", heightDisplay, texts.height)
  settingSliders.drawRow(tuner, ranges, sliders.brakeForce, sliders.brakeBias)
  settingSliders.drawRow(tuner, ranges, sliders.handbrake)
end

local function drawParts(slots)
  widgets.section("PARTS", common.parts)
  if #slots == 0 then
    widgets.mutedText("The game has no other suspension or brake parts for this vehicle.")
    return
  end
  if widgets.button("Restore original suspension and brakes", simpleTune_suspension.hasChanges()) then
    simpleTune_suspension.restoreOriginals()
    return
  end
  widgets.info(texts.restore)
  im.SameLine()
  widgets.mutedText("Choosing a part rebuilds the car on the spot.")
  local slot, option = slotTable.draw("simpleTuneSuspension", slots, function(slot) return partInfo[slot.category] end)
  if slot then simpleTune_suspension.fit(slot, option) end
end

function M.draw(state)
  local info = state.info
  if not info then -- works without an engine too, for example on a trailer
    widgets.mutedText("Waiting for the vehicle...")
    return
  end
  local ranges = simpleTune_chassisTuner.getRanges()
  if ranges and not tableIsEmpty(ranges) then
    drawPresets()
    drawSliders(ranges)
  end
  local slots = simpleTune_suspension.getSlots()
  if slots then
    drawParts(slots)
  else
    widgets.errorText("The suspension and brakes could not be read. See the console for details.")
  end
end

return M
