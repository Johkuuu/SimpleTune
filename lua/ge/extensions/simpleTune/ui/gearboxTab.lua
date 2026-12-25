-- SimpleTune: Gearbox Swap tab. Lists every gearbox in the catalog and swaps to the chosen one.

local M = {}

local readiness = require("simpleTune/ui/readiness")
local swapPage = require("simpleTune/ui/swapPage")
local texts = require("simpleTune/ui/partInfo").gearboxTab

M.id = "gearbox"
M.title = "Gearbox Swap"
M.group = "drivetrain" -- the menu category, see tabGroups.lua
M.order = 26
M.standsStill = true -- only the list scrolls (see tabRegistry.lua)

local typeNames = {manualGearbox = "Manual", sequentialGearbox = "Sequential", automaticGearbox = "Automatic", dctGearbox = "Dual clutch",
  cvtGearbox = "CVT"}

local function describeRatios(gearbox)
  if not gearbox.gears then return "Stepless" end
  if not gearbox.ratios then return "Ratios: not known" end
  local ratios = {}
  for gear, ratio in ipairs(gearbox.ratios) do ratios[gear] = string.format("%.2f", ratio) end
  return "Ratios: " .. table.concat(ratios, " / ")
end

local function makeRow(gearbox)
  return {
    cells = {typeNames[gearbox.gearboxType] or "-", gearbox.gears and string.format("%d", gearbox.gears) or "-"},
    tooltip = string.format("%s\n%s\n%s", tostring(gearbox.displayName), tostring(gearbox.vehicleName), describeRatios(gearbox))
  }
end

-- The game's own name of the type has the short form in it, for example "dctGearbox".
local function getMoreWords(gearbox)
  return (typeNames[gearbox.gearboxType] or "") .. " " .. tostring(gearbox.gearboxType)
end

local function getBlockReason(info)
  if info and info.deviceType == "electricMotor" then return "Electric cars keep their own gearing." end
  local reason = readiness.getBlockReason(info)
  if reason then return reason end
  local driveline = info.stock and info.stock.driveline
  if driveline and not driveline.hasGearbox then return "This vehicle has no gearbox to change." end
end

M.draw = swapPage.new({
  noun = "gearbox",
  list = {
    id = "simpleTuneGearboxes", makeRow = makeRow, getMoreWords = getMoreWords,
    columns = {{"Gearbox", 3}, {"From", 3}, {"Type", 1.3}, {"Gears", 0.8}}
  },
  texts = texts,
  note = "The car keeps its axles and final drive, so another gearbox can gear it shorter or longer. "
    .. "Swapping rebuilds the car on the spot.",
  getEntries = function() return simpleTune_catalog.getGearboxes() end,
  find = function(folder, part) return simpleTune_catalog.findGearbox(folder, part) end,
  swap = function(vehicleId, gearbox) simpleTune_swapper.swapGearbox(vehicleId, gearbox) end,
  restore = function(vehicleId) simpleTune_swapper.restoreGearbox(vehicleId) end,
  getSwap = function(info) return info.gearboxSwap end,
  hasRequest = function(vehicleId) return simpleTune_swapper.hasRequest(vehicleId, "gearbox") end,
  showsFitted = true,
  getBlockReason = getBlockReason
})

return M
