-- SimpleTune: Engine Swap tab. Lists every engine in the catalog and swaps to the chosen one.

local M = {}

local readiness = require("simpleTune/ui/readiness")
local swapPage = require("simpleTune/ui/swapPage")
local texts = require("simpleTune/ui/partInfo").engineTab

M.id = "engine"
M.title = "Engine Swap"
M.group = "engine" -- the menu category, see tabGroups.lua
M.order = 10

local kwToHp = 1.34102 -- to bhp, the mod's own power unit

-- The catalog comes from the files of other mods and from a cache on disk, so a figure can
-- be missing or be something no text can be made of. Returns nil for those.
local function finite(value)
  return type(value) == "number" and value == value and math.abs(value) ~= math.huge and value or nil
end

local function makeRow(engine)
  local units = simpleTune_units
  local powerKW, torque, maxRPM = finite(engine.powerKW), finite(engine.torque), finite(engine.maxRPM)
  return {
    cells = {powerKW and units.text("power", powerKW * kwToHp) or "-", torque and units.text("torque", torque) or "-", engine.fuel or "-"},
    tooltip = string.format("%s\n%s\nRedline: %s", tostring(engine.displayName), tostring(engine.vehicleName),
      maxRPM and string.format("%d RPM", math.floor(maxRPM + 0.5)) or "not known")
  }
end

M.draw = swapPage.new({
  noun = "engine",
  list = {
    id = "simpleTuneEngines", makeRow = makeRow,
    columns = {{"Engine", 3}, {"From", 3}, {"Power", 1}, {"Torque", 1.1}, {"Fuel", 1.1}}
  },
  texts = texts,
  note = "Power is the bare engine's, without turbo, supercharger or upgrades. Fitted with its "
    .. "intake and exhaust it makes a little less. Swapping rebuilds the car on the spot.",
  getEntries = function() return simpleTune_catalog.getEngines() end,
  find = function(folder, part) return simpleTune_catalog.findEngine(folder, part) end,
  swap = function(vehicleId, engine) simpleTune_swapper.swap(vehicleId, engine) end,
  restore = function(vehicleId) simpleTune_swapper.restore(vehicleId) end,
  getSwap = function(info) return info.swap end,
  getBlockReason = readiness.getBlockReason
})

return M
