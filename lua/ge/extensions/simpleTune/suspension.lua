-- SimpleTune: suspension and brake parts of the current vehicle.

local M = {}

M.dependencies = {"simpleTune_bridge"}

local group = require("simpleTune/parts/partGroup").new("suspension")

M.onSimpleTuneEngineReady = group.invalidate

M.getSlots = group.getSlots
M.hasChanges = group.hasChanges
M.fit = group.fit
M.restoreOriginals = group.restoreOriginals

return M
