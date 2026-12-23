-- SimpleTune: checks shared by the tabs that rebuild the vehicle.

local M = {}

local widgets = require("simpleTune/ui/widgets")

-- Starts loading the catalog if needed. Returns true once it can be used,
-- otherwise draws what is going on.
function M.drawCatalogStatus()
  simpleTune_catalog.ensureLoaded()
  local status, progress = simpleTune_catalog.getStatus()
  if status == "scanning" then
    widgets.progress("Finding engines and gearboxes. This is only needed after a change to the game, SimpleTune or your mods.", progress)
  elseif status == "failed" then
    widgets.errorText("The engines and gearboxes could not be read. See the console for details.")
  end
  return status == "ready"
end

-- Returns why the current vehicle's engine can't be changed, or nil if it can.
-- allowsElectric: the caller also works with electric motors.
function M.getBlockReason(info, allowsElectric)
  if not info then return "Waiting for the vehicle..." end
  if not info.hasEngine then return "This vehicle has no engine to change." end
  if info.deviceType ~= "combustionEngine" and not allowsElectric then
    return "Electric cars keep their own motors. Their power is on the Quick Tune page, other motors on the Drivetrain page."
  end
end

return M
