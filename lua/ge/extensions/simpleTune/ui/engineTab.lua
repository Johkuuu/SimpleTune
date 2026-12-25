-- SimpleTune: Engine Swap tab. Lists every engine in the catalog and swaps to the chosen one.

local M = {}

local readiness = require("simpleTune/ui/readiness")
local swapPage = require("simpleTune/ui/swapPage")
local texts = require("simpleTune/ui/partInfo").engineTab
local widgets = require("simpleTune/ui/widgets")

M.id = "engine"
M.title = "Engine Swap"
M.group = "engine" -- the menu category, see tabGroups.lua
M.order = 10
M.standsStill = true -- only the list scrolls (see tabRegistry.lua)

local kwToHp = 1.34102 -- to bhp, the mod's own power unit

-- The catalog comes from the files of other mods and from a cache on disk, so a figure can
-- be missing or be something no text can be made of. Returns nil for those.
local function finite(value)
  return type(value) == "number" and value == value and math.abs(value) ~= math.huge and value or nil
end

local function makeRow(engine)
  local units = simpleTune_units
  local powerKW, torque, maxRPM, weight = finite(engine.powerKW), finite(engine.torque), finite(engine.maxRPM), finite(engine.weight)
  return {
    cells = {powerKW and units.text("power", powerKW * kwToHp) or "-", torque and units.text("torque", torque) or "-",
      weight and units.text("weight", weight) or "-", engine.fuel or "-"},
    tooltip = string.format("%s\n%s\nRedline: %s", tostring(engine.displayName), tostring(engine.vehicleName),
      maxRPM and string.format("%d RPM", math.floor(maxRPM + 0.5)) or "not known")
  }
end

local shownWeight, shownRevision, weightText -- the text is made once per swap

-- What the swapped engine weighs, and how much that changes the car.
local function drawWeight(info)
  local swap = info.swap
  if not swap or not swap.applied then return end
  local weight, revision = swap.weight, simpleTune_units.revision()
  if not weight then
    widgets.mutedText("The weight of one of the two engines is not known, so the car weighs what it did before.")
    return
  end
  if weight ~= shownWeight or revision ~= shownRevision then
    shownWeight, shownRevision = weight, revision
    local change = weight.new - weight.own
    local newText, changeText = simpleTune_units.text("weight", weight.new), simpleTune_units.text("weight", math.abs(change))
    if changeText == simpleTune_units.text("weight", 0) then
      weightText = newText .. ", the same as the car's own one"
    else
      weightText = string.format("%s, the car is %s %s", newText, changeText, change < 0 and "lighter" or "heavier")
    end
  end
  widgets.labelValue("Weight of this engine:", weightText)
end

M.draw = swapPage.new({
  noun = "engine",
  list = {
    id = "simpleTuneEngineList", makeRow = makeRow,
    getMoreWords = function(engine) return engine.fuel end,
    columns = {{"Engine", 2.9}, {"From", 2.5}, {"Power", 1}, {"Torque", 1.1}, {"Weight", 1}, {"Fuel", 1.3}}
  },
  texts = texts,
  note = "Power is the bare engine's, without turbo, supercharger or upgrades. With its intake "
    .. "and exhaust it can make a little less or more. Swapping rebuilds the car on the spot.",
  getEntries = function() return simpleTune_catalog.getEngines() end,
  find = function(folder, part) return simpleTune_catalog.findEngine(folder, part) end,
  swap = function(vehicleId, engine) simpleTune_swapper.swap(vehicleId, engine) end,
  restore = function(vehicleId) simpleTune_swapper.restore(vehicleId) end,
  getSwap = function(info) return info.swap end,
  hasRequest = function(vehicleId) return simpleTune_swapper.hasRequest(vehicleId, "engine") end,
  drawFitted = drawWeight,
  getBlockReason = readiness.getBlockReason
})

return M
