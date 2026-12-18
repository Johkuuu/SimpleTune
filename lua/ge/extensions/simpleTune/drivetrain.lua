-- SimpleTune: drivetrain parts of the current vehicle: gearbox, transfer case,
-- differentials and similar. They always come from the car itself.

local M = {}

M.dependencies = {"simpleTune_bridge"}

local group = require("simpleTune/parts/partGroup").new("drivetrain")

M.onSimpleTuneEngineReady = group.invalidate

M.getSlots = group.getSlots
M.hasChanges = group.hasChanges
M.fit = group.fit
M.restoreOriginals = group.restoreOriginals

return M
